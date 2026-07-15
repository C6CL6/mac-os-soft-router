import CryptoKit
import Foundation
import LicenseCore

struct LicenseState: Equatable {
    let billingGateEnabled: Bool
    let machineCode: String
    let trialStartDate: Date
    let trialEndDate: Date
    let trialDaysUsed: Int
    let trialDaysRemaining: Int
    let licenseExpiryDate: Date?
    let now: Date

    var trialActive: Bool { trialDaysRemaining > 0 }
    var licenseActive: Bool { licenseExpiryDate.map { now < $0 } ?? false }
    var allowsGatewayControl: Bool { !billingGateEnabled || trialActive || licenseActive }

    var title: String {
        if !billingGateEnabled { return "管理员已关闭收费" }
        if licenseActive { return "已授权" }
        if trialActive { return "试用中" }
        return "试用已结束"
    }

    var detail: String {
        if !billingGateEnabled {
            return "当前不会限制启动、停止和开机自启等网关操作。"
        }
        if let licenseExpiryDate, licenseActive {
            return "机器绑定授权有效期至 \(Self.displayDateFormatter.string(from: licenseExpiryDate))。"
        }
        if trialActive {
            return "免费试用还剩 \(trialDaysRemaining) 天，至 \(Self.displayDateFormatter.string(from: trialEndDate))。"
        }
        return "试用已经结束，请复制授权申请码购买机器绑定授权。"
    }

    private static let displayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

enum LicenseActivationError: LocalizedError, Equatable {
    case invalidFormat
    case invalidSignature
    case legacyLicenseUnsupported
    case machineMismatch
    case expired

    var errorDescription: String? {
        switch self {
        case .invalidFormat: return "授权码格式不正确。"
        case .invalidSignature: return "授权码签名无效或内容已被修改。"
        case .legacyLicenseUnsupported: return "旧版授权码已停用，请重新获取机器绑定授权码。"
        case .machineMismatch: return "该授权码属于另一台 Mac，请使用本机授权申请码重新购买。"
        case .expired: return "授权码已经过期。"
        }
    }
}

final class LicenseService {
    static var licenseCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    let machineCode: String

    private let defaults: UserDefaults
    private let persistence: LicensePersistence
    private let publicKey: P256.Signing.PublicKey
    private let billingGateEnabledKey = "license.billingGateEnabled"
    private let legacyTrialStartKey = "license.trialStart"

    convenience init(defaults: UserDefaults = .standard) {
        let machineCode = MachineIdentity.currentCode()
        #if ALIPAY_SANDBOX_PAYMENT
        let persistenceService = "com.a-tube.mac-mini-vpn-gateway.license.alipay-sandbox"
        let publicKey = SandboxCloudLicensePublicKey.publicKey
        #elseif TEST_PAYMENT
        let persistenceService = "com.a-tube.mac-mini-vpn-gateway.license.test-payment"
        let publicKey = LicensePublicKey.publicKey
        #else
        let persistenceService = "com.a-tube.mac-mini-vpn-gateway.license"
        let publicKey = LicensePublicKey.publicKey
        #endif
        self.init(
            defaults: defaults,
            machineCode: machineCode,
            persistence: KeychainLicensePersistence(service: persistenceService, machineCode: machineCode),
            publicKey: publicKey
        )
    }

    init(
        defaults: UserDefaults,
        machineCode: String,
        persistence: LicensePersistence,
        publicKey: P256.Signing.PublicKey
    ) {
        self.defaults = defaults
        self.machineCode = machineCode
        self.persistence = persistence
        self.publicKey = publicKey
    }

    func currentState(now: Date = Date()) -> LicenseState {
        let trialStart = ensureTrialStarted(now: now)
        let used = trialDaysUsed(from: trialStart, now: now)
        let expiry = verifiedStoredPayload().map { Date(timeIntervalSince1970: TimeInterval($0.expiresAt)) }
        return LicenseState(
            billingGateEnabled: billingGateEnabled,
            machineCode: machineCode,
            trialStartDate: trialStart,
            trialEndDate: Self.licenseCalendar.date(byAdding: .day, value: 15, to: trialStart) ?? trialStart,
            trialDaysUsed: used,
            trialDaysRemaining: max(0, 15 - used),
            licenseExpiryDate: expiry,
            now: now
        )
    }

    func authorizationRequest(now: Date = Date()) -> String {
        let state = currentState(now: now)
        let payload = LicenseRequestPayload(
            machineCode: machineCode,
            requestedAt: Int64(now.timeIntervalSince1970),
            trialStartAt: Int64(state.trialStartDate.timeIntervalSince1970),
            trialDaysUsed: state.trialDaysUsed,
            trialDaysRemaining: state.trialDaysRemaining,
            currentLicense: persistence.licenseKey
        )
        return (try? LicenseCodec.encodeRequest(payload)) ?? ""
    }

    var billingGateEnabled: Bool {
        get {
            guard BuildConfiguration.allowsBillingOverride else { return true }
            if defaults.object(forKey: billingGateEnabledKey) == nil { return true }
            return defaults.bool(forKey: billingGateEnabledKey)
        }
        set {
            guard BuildConfiguration.allowsBillingOverride else { return }
            defaults.set(newValue, forKey: billingGateEnabledKey)
        }
    }

    @discardableResult
    func activate(key: String, now: Date = Date()) throws -> LicenseState {
        let payload: SignedLicensePayload
        do {
            payload = try LicenseCodec.verify(key, publicKey: publicKey)
        } catch let error as LicenseCodecError {
            switch error {
            case .legacyLicenseUnsupported: throw LicenseActivationError.legacyLicenseUnsupported
            case .invalidSignature: throw LicenseActivationError.invalidSignature
            case .invalidFormat where key.hasPrefix("MOSR2."): throw LicenseActivationError.invalidSignature
            default: throw LicenseActivationError.invalidFormat
            }
        } catch {
            throw LicenseActivationError.invalidFormat
        }
        guard payload.machineCode == machineCode else {
            throw LicenseActivationError.machineMismatch
        }
        guard Date(timeIntervalSince1970: TimeInterval(payload.expiresAt)) > now else {
            throw LicenseActivationError.expired
        }
        persistence.licenseKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        return currentState(now: now)
    }

    func setBillingGateEnabled(_ enabled: Bool) {
        billingGateEnabled = enabled
    }

    private func ensureTrialStarted(now: Date) -> Date {
        if let existing = persistence.trialStartDate {
            return existing
        }
        let migrated: Date
        if defaults.object(forKey: legacyTrialStartKey) != nil {
            migrated = Date(timeIntervalSince1970: defaults.double(forKey: legacyTrialStartKey))
        } else {
            migrated = now
        }
        let start = Self.licenseCalendar.startOfDay(for: migrated)
        persistence.trialStartDate = start
        return start
    }

    private func trialDaysUsed(from start: Date, now: Date) -> Int {
        let startDay = Self.licenseCalendar.startOfDay(for: start)
        let currentDay = Self.licenseCalendar.startOfDay(for: now)
        let days = Self.licenseCalendar.dateComponents([.day], from: startDay, to: currentDay).day ?? 0
        return min(15, max(0, days))
    }

    private func verifiedStoredPayload() -> SignedLicensePayload? {
        guard let key = persistence.licenseKey,
              let payload = try? LicenseCodec.verify(key, publicKey: publicKey),
              payload.machineCode == machineCode
        else {
            return nil
        }
        return payload
    }
}

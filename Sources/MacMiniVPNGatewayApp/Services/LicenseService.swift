import CryptoKit
import Foundation

enum LicensePlan: String, CaseIterable, Identifiable {
    case ten
    case month
    case quarter
    case year

    var id: String { rawValue }

    var code: String {
        switch self {
        case .ten:
            return "TEN"
        case .month:
            return "MONTH"
        case .quarter:
            return "QUARTER"
        case .year:
            return "YEAR"
        }
    }

    var localizedName: String {
        switch self {
        case .ten:
            return "10 天"
        case .month:
            return "30 天"
        case .quarter:
            return "90 天"
        case .year:
            return "1 年"
        }
    }

    var priceText: String {
        switch self {
        case .ten:
            return "4.8 元"
        case .month:
            return "9.8 元"
        case .quarter:
            return "19.8 元"
        case .year:
            return "59.8 元"
        }
    }

    var durationDays: Int {
        switch self {
        case .ten:
            return 10
        case .month:
            return 30
        case .quarter:
            return 90
        case .year:
            return 365
        }
    }

    static func plan(forCode code: String) -> LicensePlan? {
        allCases.first { $0.code == code.uppercased() }
    }
}

struct LicenseState: Equatable {
    let billingGateEnabled: Bool
    let trialStartDate: Date?
    let trialEndDate: Date?
    let licenseExpiryDate: Date?
    let now: Date

    var trialActive: Bool {
        guard let trialEndDate else {
            return false
        }
        return now < trialEndDate
    }

    var licenseActive: Bool {
        guard let licenseExpiryDate else {
            return false
        }
        return now < licenseExpiryDate
    }

    var allowsGatewayControl: Bool {
        !billingGateEnabled || trialActive || licenseActive
    }

    var title: String {
        if !billingGateEnabled {
            return "管理员已关闭收费"
        }
        if licenseActive {
            return "已授权"
        }
        if trialActive {
            return "试用中"
        }
        return "试用已结束"
    }

    var detail: String {
        if !billingGateEnabled {
            return "当前不会限制启动、停止和开机自启等网关操作。"
        }
        if let licenseExpiryDate, licenseActive {
            return "授权有效期至 \(Self.displayDateFormatter.string(from: licenseExpiryDate))。"
        }
        if let trialEndDate, trialActive {
            return "免费试用期至 \(Self.displayDateFormatter.string(from: trialEndDate))。"
        }
        return "请输入授权码后继续使用网关控制功能。"
    }

    private static let displayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()
}

enum LicenseActivationError: LocalizedError, Equatable {
    case invalidFormat
    case invalidChecksum
    case expired

    var errorDescription: String? {
        switch self {
        case .invalidFormat:
            return "授权码格式不正确。"
        case .invalidChecksum:
            return "授权码校验失败。"
        case .expired:
            return "授权码已经过期。"
        }
    }
}

struct LicenseKeyGenerator {
    static let secret = "A-tube-Mac-OS-Soft-Router-License-v1"

    static func makeKey(plan: LicensePlan, expiresAt: Date, calendar: Calendar = LicenseService.licenseCalendar) -> String {
        let expiry = compactDateFormatter(calendar: calendar).string(from: expiresAt)
        let checksum = checksum(planCode: plan.code, expiry: expiry)
        return "MOSR-\(plan.code)-\(expiry)-\(checksum)"
    }

    static func parse(_ key: String, calendar: Calendar = LicenseService.licenseCalendar) throws -> (plan: LicensePlan, expiry: Date) {
        let parts = key.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().split(separator: "-").map(String.init)
        guard parts.count == 4, parts[0] == "MOSR", let plan = LicensePlan.plan(forCode: parts[1]) else {
            throw LicenseActivationError.invalidFormat
        }

        let expiryText = parts[2]
        guard let expiryDay = compactDateFormatter(calendar: calendar).date(from: expiryText) else {
            throw LicenseActivationError.invalidFormat
        }

        let expectedChecksum = checksum(planCode: plan.code, expiry: expiryText)
        guard parts[3] == expectedChecksum else {
            throw LicenseActivationError.invalidChecksum
        }

        return (plan, calendar.endOfDay(for: expiryDay))
    }

    private static func checksum(planCode: String, expiry: String) -> String {
        let payload = "MOSR|\(planCode)|\(expiry)|\(secret)"
        let digest = SHA256.hash(data: Data(payload.utf8))
        return digest.map { String(format: "%02X", $0) }.joined().prefix(10).description
    }

    private static func compactDateFormatter(calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyyMMdd"
        return formatter
    }
}

final class LicenseService {
    static var licenseCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    private let defaults: UserDefaults

    private let billingGateEnabledKey = "license.billingGateEnabled"
    private let trialStartKey = "license.trialStart"
    private let licenseExpiryKey = "license.expiry"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func currentState(now: Date = Date()) -> LicenseState {
        ensureTrialStarted(now: now)
        let trialStart = date(forKey: trialStartKey)
        let trialEnd = trialStart.flatMap { Self.licenseCalendar.date(byAdding: .day, value: 15, to: $0) }
        return LicenseState(
            billingGateEnabled: billingGateEnabled,
            trialStartDate: trialStart,
            trialEndDate: trialEnd,
            licenseExpiryDate: date(forKey: licenseExpiryKey),
            now: now
        )
    }

    var billingGateEnabled: Bool {
        get {
            guard BuildConfiguration.allowsBillingOverride else {
                return true
            }
            if defaults.object(forKey: billingGateEnabledKey) == nil {
                return true
            }
            return defaults.bool(forKey: billingGateEnabledKey)
        }
        set {
            guard BuildConfiguration.allowsBillingOverride else {
                return
            }
            defaults.set(newValue, forKey: billingGateEnabledKey)
        }
    }

    @discardableResult
    func activate(key: String, now: Date = Date()) throws -> LicenseState {
        let parsed = try LicenseKeyGenerator.parse(key)
        guard parsed.expiry > now else {
            throw LicenseActivationError.expired
        }
        defaults.set(parsed.expiry.timeIntervalSince1970, forKey: licenseExpiryKey)
        return currentState(now: now)
    }

    func setBillingGateEnabled(_ enabled: Bool) {
        billingGateEnabled = enabled
    }

    private func ensureTrialStarted(now: Date) {
        if defaults.object(forKey: trialStartKey) == nil {
            defaults.set(now.timeIntervalSince1970, forKey: trialStartKey)
        }
    }

    private func date(forKey key: String) -> Date? {
        guard defaults.object(forKey: key) != nil else {
            return nil
        }
        return Date(timeIntervalSince1970: defaults.double(forKey: key))
    }
}

private extension Calendar {
    func endOfDay(for date: Date) -> Date {
        let start = startOfDay(for: date)
        return self.date(byAdding: DateComponents(day: 1, second: -1), to: start) ?? date
    }
}

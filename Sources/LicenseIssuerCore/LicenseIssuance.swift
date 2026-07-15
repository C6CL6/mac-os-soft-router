import CryptoKit
import Foundation
import LicenseCore

public struct LicenseIssueResult: Equatable {
    public let payload: SignedLicensePayload
    public let licenseKey: String
    public let trialBonusDays: Int
    public let totalDays: Int
}

public enum LicenseIssuanceError: LocalizedError, Equatable {
    case invalidMachineCode
    case invalidCurrentLicense
    case currentLicenseMachineMismatch

    public var errorDescription: String? {
        switch self {
        case .invalidMachineCode: return "授权申请码中的机器码无效。"
        case .invalidCurrentLicense: return "授权申请码中的现有授权无法验证。"
        case .currentLicenseMachineMismatch: return "现有授权与申请机器不匹配。"
        }
    }
}

public enum LicenseIssuance {
    public static func issue(
        plan: LicensePlan,
        requestCode: String,
        now: Date,
        privateKey: P256.Signing.PrivateKey,
        priorRecord: IssuerLedgerRecord? = nil
    ) throws -> LicenseIssueResult {
        let request = try LicenseCodec.decodeRequest(requestCode)
        guard isValidMachineCode(request.machineCode) else {
            throw LicenseIssuanceError.invalidMachineCode
        }

        let calendar = utcCalendar
        let nowDay = calendar.startOfDay(for: now)
        var trialBonusDays = 0
        var baseDate = nowDay

        if let priorRecord {
            guard priorRecord.machineCode == request.machineCode else {
                throw LicenseIssuanceError.currentLicenseMachineMismatch
            }
            let recordedExpiry = Date(timeIntervalSince1970: TimeInterval(priorRecord.latestExpiry))
            if recordedExpiry > now {
                baseDate = recordedExpiry
            }
        } else if let current = request.currentLicense, !current.isEmpty {
            let payload: SignedLicensePayload
            do {
                payload = try LicenseCodec.verify(current, publicKey: privateKey.publicKey)
            } catch {
                throw LicenseIssuanceError.invalidCurrentLicense
            }
            guard payload.machineCode == request.machineCode else {
                throw LicenseIssuanceError.currentLicenseMachineMismatch
            }
            let currentExpiry = Date(timeIntervalSince1970: TimeInterval(payload.expiresAt))
            if currentExpiry > now {
                baseDate = currentExpiry
            }
        } else {
            let trialStart = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(request.trialStartAt)))
            let used = calendar.dateComponents([.day], from: trialStart, to: nowDay).day ?? 0
            trialBonusDays = max(0, 15 - min(15, max(0, used)))
        }

        let totalDays = plan.durationDays + trialBonusDays
        let added = calendar.date(byAdding: .day, value: totalDays, to: baseDate) ?? baseDate
        let expiry = endOfDay(added, calendar: calendar)
        let payload = SignedLicensePayload(
            licenseID: UUID().uuidString.uppercased(),
            machineCode: request.machineCode,
            plan: plan,
            issuedAt: Int64(now.timeIntervalSince1970),
            expiresAt: Int64(expiry.timeIntervalSince1970)
        )
        return LicenseIssueResult(
            payload: payload,
            licenseKey: try LicenseCodec.sign(payload, privateKey: privateKey),
            trialBonusDays: trialBonusDays,
            totalDays: totalDays
        )
    }

    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private static func endOfDay(_ date: Date, calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: DateComponents(day: 1, second: -1), to: start) ?? date
    }

    private static func isValidMachineCode(_ value: String) -> Bool {
        let parts = value.split(separator: "-")
        guard parts.count == 8, parts[0] == "MOSR", parts[1] == "MAC" else { return false }
        return parts.dropFirst(2).allSatisfy { part in
            part.count == 4 && part.allSatisfy { $0.isHexDigit && !$0.isLowercase }
        }
    }
}

import Foundation

public enum LicensePlan: String, CaseIterable, Codable, Identifiable, Sendable {
    case ten
    case month
    case quarter
    case year

    public var id: String { rawValue }

    public var code: String {
        rawValue.uppercased()
    }

    public var localizedName: String {
        switch self {
        case .ten: return "10 天"
        case .month: return "30 天"
        case .quarter: return "90 天"
        case .year: return "1 年"
        }
    }

    public var priceText: String {
        switch self {
        case .ten: return "4.8 元"
        case .month: return "9.8 元"
        case .quarter: return "19.8 元"
        case .year: return "59.8 元"
        }
    }

    public var durationDays: Int {
        switch self {
        case .ten: return 10
        case .month: return 30
        case .quarter: return 90
        case .year: return 365
        }
    }
}

public struct SignedLicensePayload: Codable, Equatable, Sendable {
    public let version: Int
    public let licenseID: String
    public let machineCode: String
    public let plan: LicensePlan
    public let issuedAt: Int64
    public let expiresAt: Int64

    public init(
        version: Int = 2,
        licenseID: String,
        machineCode: String,
        plan: LicensePlan,
        issuedAt: Int64,
        expiresAt: Int64
    ) {
        self.version = version
        self.licenseID = licenseID
        self.machineCode = machineCode
        self.plan = plan
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt
    }
}

public struct LicenseRequestPayload: Codable, Equatable, Sendable {
    public let version: Int
    public let machineCode: String
    public let requestedAt: Int64
    public let trialStartAt: Int64
    public let trialDaysUsed: Int
    public let trialDaysRemaining: Int
    public let currentLicense: String?

    public init(
        version: Int = 1,
        machineCode: String,
        requestedAt: Int64,
        trialStartAt: Int64,
        trialDaysUsed: Int,
        trialDaysRemaining: Int,
        currentLicense: String?
    ) {
        self.version = version
        self.machineCode = machineCode
        self.requestedAt = requestedAt
        self.trialStartAt = trialStartAt
        self.trialDaysUsed = trialDaysUsed
        self.trialDaysRemaining = trialDaysRemaining
        self.currentLicense = currentLicense
    }
}

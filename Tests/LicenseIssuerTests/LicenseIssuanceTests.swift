import CryptoKit
import XCTest
@testable import LicenseCore
@testable import LicenseIssuerCore

final class LicenseIssuanceTests: XCTestCase {
    private let machineCode = "MOSR-MAC-AAAA-BBBB-CCCC-DDDD-EEEE-FFFF"

    func testQuarterAddsTenUnusedTrialDaysAfterFiveDaysUsed() throws {
        let privateKey = P256.Signing.PrivateKey()
        let request = try requestCode(start: date("2026-07-09"), requested: date("2026-07-14"))

        let result = try LicenseIssuance.issue(
            plan: .quarter,
            requestCode: request,
            now: date("2026-07-14"),
            privateKey: privateKey
        )

        XCTAssertEqual(result.trialBonusDays, 10)
        XCTAssertEqual(result.totalDays, 100)
        XCTAssertEqual(result.payload.expiresAt, Int64(endOfDay("2026-10-22").timeIntervalSince1970))
        XCTAssertEqual(try LicenseCodec.verify(result.licenseKey, publicKey: privateKey.publicKey), result.payload)
    }

    func testQuarterAddsNoTrialAfterFifteenDaysUsed() throws {
        let privateKey = P256.Signing.PrivateKey()
        let request = try requestCode(start: date("2026-07-09"), requested: date("2026-07-25"))

        let result = try LicenseIssuance.issue(
            plan: .quarter,
            requestCode: request,
            now: date("2026-07-25"),
            privateKey: privateKey
        )

        XCTAssertEqual(result.trialBonusDays, 0)
        XCTAssertEqual(result.totalDays, 90)
        XCTAssertEqual(result.payload.expiresAt, Int64(endOfDay("2026-10-23").timeIntervalSince1970))
    }

    func testActiveLicenseRenewalExtendsExpiryWithoutTrialBonus() throws {
        let privateKey = P256.Signing.PrivateKey()
        let currentPayload = SignedLicensePayload(
            licenseID: "existing",
            machineCode: machineCode,
            plan: .quarter,
            issuedAt: Int64(date("2026-07-01").timeIntervalSince1970),
            expiresAt: Int64(endOfDay("2026-08-01").timeIntervalSince1970)
        )
        let currentKey = try LicenseCodec.sign(currentPayload, privateKey: privateKey)
        let request = try requestCode(
            start: date("2026-07-09"),
            requested: date("2026-07-14"),
            currentLicense: currentKey
        )

        let result = try LicenseIssuance.issue(
            plan: .month,
            requestCode: request,
            now: date("2026-07-14"),
            privateKey: privateKey
        )

        XCTAssertEqual(result.trialBonusDays, 0)
        XCTAssertEqual(result.totalDays, 30)
        XCTAssertEqual(result.payload.expiresAt, Int64(endOfDay("2026-08-31").timeIntervalSince1970))
    }

    func testIssuerLedgerPreventsSecondTrialBonusWhenRequestOmitsCurrentLicense() throws {
        let privateKey = P256.Signing.PrivateKey()
        let request = try requestCode(start: date("2026-07-09"), requested: date("2026-07-14"))
        let priorRecord = IssuerLedgerRecord(
            machineCode: machineCode,
            latestExpiry: Int64(endOfDay("2026-10-22").timeIntervalSince1970),
            firstIssuedAt: Int64(date("2026-07-14").timeIntervalSince1970)
        )

        let result = try LicenseIssuance.issue(
            plan: .month,
            requestCode: request,
            now: date("2026-07-20"),
            privateKey: privateKey,
            priorRecord: priorRecord
        )

        XCTAssertEqual(result.trialBonusDays, 0)
        XCTAssertEqual(result.totalDays, 30)
        XCTAssertEqual(result.payload.expiresAt, Int64(endOfDay("2026-11-21").timeIntervalSince1970))
    }

    private func requestCode(start: Date, requested: Date, currentLicense: String? = nil) throws -> String {
        let used = min(15, max(0, Calendar.utc.dateComponents([.day], from: start, to: requested).day ?? 0))
        return try LicenseCodec.encodeRequest(
            LicenseRequestPayload(
                machineCode: machineCode,
                requestedAt: Int64(requested.timeIntervalSince1970),
                trialStartAt: Int64(start.timeIntervalSince1970),
                trialDaysUsed: used,
                trialDaysRemaining: max(0, 15 - used),
                currentLicense: currentLicense
            )
        )
    }

    private func date(_ value: String) -> Date { Calendar.utc.date(value) }
    private func endOfDay(_ value: String) -> Date {
        let calendar = Calendar.utc
        return calendar.date(byAdding: DateComponents(day: 1, second: -1), to: calendar.startOfDay(for: date(value)))!
    }
}

private extension Calendar {
    static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    func date(_ value: String) -> Date {
        let parts = value.split(separator: "-").compactMap { Int($0) }
        return date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!
    }
}

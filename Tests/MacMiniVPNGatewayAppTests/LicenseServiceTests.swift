import CryptoKit
import XCTest
@testable import LicenseCore
@testable import MacMiniVPNGatewayApp

final class LicenseServiceTests: XCTestCase {
    private let machineCode = "MOSR-MAC-AAAA-BBBB-CCCC-DDDD-EEEE-FFFF"

    func testFirstLaunchStartsOneTimeFifteenDayTrial() {
        let persistence = InMemoryLicensePersistence()
        let service = makeService(persistence: persistence)

        let state = service.currentState(now: date("2026-07-09"))

        XCTAssertEqual(state.trialStartDate, date("2026-07-09"))
        XCTAssertEqual(state.trialEndDate, date("2026-07-24"))
        XCTAssertEqual(state.trialDaysUsed, 0)
        XCTAssertEqual(state.trialDaysRemaining, 15)
        XCTAssertTrue(state.trialActive)
    }

    func testTrialUsesNaturalDaysAndKeepsOnlyUnusedDays() {
        let persistence = InMemoryLicensePersistence(trialStartDate: date("2026-07-09"))
        let service = makeService(persistence: persistence)

        let state = service.currentState(now: date("2026-07-14"))

        XCTAssertEqual(state.trialDaysUsed, 5)
        XCTAssertEqual(state.trialDaysRemaining, 10)
    }

    func testExpiredTrialBlocksGatewayControl() {
        let persistence = InMemoryLicensePersistence(trialStartDate: date("2026-07-09"))
        let service = makeService(persistence: persistence)

        let state = service.currentState(now: date("2026-07-25"))

        XCTAssertEqual(state.trialDaysUsed, 15)
        XCTAssertEqual(state.trialDaysRemaining, 0)
        XCTAssertFalse(state.allowsGatewayControl)
    }

    func testSignedLicenseForThisMachineActivates() throws {
        let signingKey = P256.Signing.PrivateKey()
        let persistence = InMemoryLicensePersistence(trialStartDate: date("2026-07-09"))
        let service = makeService(persistence: persistence, publicKey: signingKey.publicKey)
        let key = try signedKey(privateKey: signingKey, machineCode: machineCode, expiry: date("2026-10-23"))

        let state = try service.activate(key: key, now: date("2026-07-25"))

        XCTAssertTrue(state.licenseActive)
        XCTAssertTrue(state.allowsGatewayControl)
        XCTAssertEqual(persistence.licenseKey, key)
    }

    func testLicenseForAnotherMachineIsRejected() throws {
        let signingKey = P256.Signing.PrivateKey()
        let service = makeService(publicKey: signingKey.publicKey)
        let key = try signedKey(
            privateKey: signingKey,
            machineCode: "MOSR-MAC-1111-2222-3333-4444-5555-6666",
            expiry: date("2026-10-23")
        )

        XCTAssertThrowsError(try service.activate(key: key, now: date("2026-07-25"))) { error in
            XCTAssertEqual(error as? LicenseActivationError, .machineMismatch)
        }
    }

    func testTamperedAndLegacyLicensesAreRejected() throws {
        let signingKey = P256.Signing.PrivateKey()
        let service = makeService(publicKey: signingKey.publicKey)
        let key = try signedKey(privateKey: signingKey, machineCode: machineCode, expiry: date("2026-10-23"))
        var parts = key.split(separator: ".").map(String.init)
        let index = parts[1].index(parts[1].startIndex, offsetBy: parts[1].count / 2)
        parts[1].replaceSubrange(index...index, with: parts[1][index] == "A" ? "B" : "A")
        let tampered = parts.joined(separator: ".")

        XCTAssertThrowsError(try service.activate(key: tampered, now: date("2026-07-25"))) { error in
            XCTAssertEqual(error as? LicenseActivationError, .invalidSignature)
        }
        XCTAssertThrowsError(try service.activate(key: "MOSR-QUARTER-20261023-AAAAAAAAAA", now: date("2026-07-25"))) { error in
            XCTAssertEqual(error as? LicenseActivationError, .legacyLicenseUnsupported)
        }
    }

    func testExpiredLicenseIsRejected() throws {
        let signingKey = P256.Signing.PrivateKey()
        let service = makeService(publicKey: signingKey.publicKey)
        let key = try signedKey(privateKey: signingKey, machineCode: machineCode, expiry: date("2026-07-24"))

        XCTAssertThrowsError(try service.activate(key: key, now: date("2026-07-25"))) { error in
            XCTAssertEqual(error as? LicenseActivationError, .expired)
        }
    }

    func testAuthorizationRequestCarriesTrialAndCurrentLicense() throws {
        let persistence = InMemoryLicensePersistence(
            trialStartDate: date("2026-07-09"),
            licenseKey: "MOSR2.current.signature"
        )
        let service = makeService(persistence: persistence)

        let request = try LicenseCodec.decodeRequest(service.authorizationRequest(now: date("2026-07-14")))

        XCTAssertEqual(request.machineCode, machineCode)
        XCTAssertEqual(request.trialDaysUsed, 5)
        XCTAssertEqual(request.trialDaysRemaining, 10)
        XCTAssertEqual(request.currentLicense, "MOSR2.current.signature")
    }

    func testLegacyTrialStartMigratesIntoKeychainPersistence() {
        let defaults = makeDefaults()
        defaults.set(date("2026-07-09").timeIntervalSince1970, forKey: "license.trialStart")
        let persistence = InMemoryLicensePersistence()
        let service = makeService(defaults: defaults, persistence: persistence)

        _ = service.currentState(now: date("2026-07-14"))

        XCTAssertEqual(persistence.trialStartDate, date("2026-07-09"))
    }

    func testBillingOverrideMatchesBuildConfiguration() {
        let service = makeService()
        _ = service.currentState(now: date("2026-07-09"))
        service.setBillingGateEnabled(false)
        let state = service.currentState(now: date("2026-07-25"))

        #if INTERNAL_BUILD
        XCTAssertTrue(state.allowsGatewayControl)
        #else
        XCTAssertFalse(state.allowsGatewayControl)
        #endif
    }

    private func makeService(
        defaults: UserDefaults? = nil,
        persistence: InMemoryLicensePersistence? = nil,
        publicKey: P256.Signing.PublicKey? = nil
    ) -> LicenseService {
        LicenseService(
            defaults: defaults ?? makeDefaults(),
            machineCode: machineCode,
            persistence: persistence ?? InMemoryLicensePersistence(),
            publicKey: publicKey ?? P256.Signing.PrivateKey().publicKey
        )
    }

    private func signedKey(
        privateKey: P256.Signing.PrivateKey,
        machineCode: String,
        expiry: Date
    ) throws -> String {
        try LicenseCodec.sign(
            SignedLicensePayload(
                licenseID: UUID().uuidString,
                machineCode: machineCode,
                plan: .quarter,
                issuedAt: Int64(date("2026-07-15").timeIntervalSince1970),
                expiresAt: Int64(expiry.timeIntervalSince1970)
            ),
            privateKey: privateKey
        )
    }

    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "license-tests-\(UUID().uuidString)")!
    }

    private func date(_ value: String) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = value.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!
    }
}

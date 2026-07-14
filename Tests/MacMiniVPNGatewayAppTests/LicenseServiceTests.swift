import XCTest
@testable import MacMiniVPNGatewayApp

final class LicenseServiceTests: XCTestCase {
    func testFirstLaunchStartsFifteenDayTrial() {
        let defaults = makeDefaults()
        let service = LicenseService(defaults: defaults)
        let now = date("2026-07-09")

        let state = service.currentState(now: now)

        XCTAssertEqual(state.trialStartDate, now)
        XCTAssertEqual(state.trialEndDate, date("2026-07-24"))
        XCTAssertTrue(state.trialActive)
        XCTAssertTrue(state.allowsGatewayControl)
        XCTAssertEqual(state.title, "试用中")
    }

    func testTrialExpiryBlocksGatewayControlWhenBillingGateIsEnabled() {
        let defaults = makeDefaults()
        let service = LicenseService(defaults: defaults)
        _ = service.currentState(now: date("2026-07-09"))

        let expired = service.currentState(now: date("2026-07-25"))

        XCTAssertFalse(expired.trialActive)
        XCTAssertFalse(expired.allowsGatewayControl)
        XCTAssertEqual(expired.title, "试用已结束")
    }

    #if !INTERNAL_BUILD
    func testPublicBuildIgnoresPersistedBillingGateOverride() {
        let defaults = makeDefaults()
        defaults.set(false, forKey: "license.billingGateEnabled")
        let service = LicenseService(defaults: defaults)
        _ = service.currentState(now: date("2026-07-09"))

        let state = service.currentState(now: date("2026-07-25"))

        XCTAssertTrue(state.billingGateEnabled)
        XCTAssertFalse(state.allowsGatewayControl)
        XCTAssertEqual(state.title, "试用已结束")
    }
    #endif

    func testValidLicenseKeyAllowsGatewayControlAfterTrialExpiry() throws {
        let defaults = makeDefaults()
        let service = LicenseService(defaults: defaults)
        _ = service.currentState(now: date("2026-07-09"))
        let key = LicenseKeyGenerator.makeKey(plan: .month, expiresAt: date("2026-08-08"))

        let activated = try service.activate(key: key, now: date("2026-07-25"))

        XCTAssertTrue(activated.licenseActive)
        XCTAssertTrue(activated.allowsGatewayControl)
        XCTAssertEqual(activated.title, "已授权")
    }

    func testInvalidLicenseKeyIsRejected() {
        let service = LicenseService(defaults: makeDefaults())

        XCTAssertThrowsError(try service.activate(key: "MOSR-MONTH-20260808-XXXXXXXXXX", now: date("2026-07-25"))) { error in
            XCTAssertEqual(error as? LicenseActivationError, .invalidChecksum)
        }
    }

    func testBillingOverrideMatchesBuildConfiguration() {
        let defaults = makeDefaults()
        let service = LicenseService(defaults: defaults)
        _ = service.currentState(now: date("2026-07-09"))
        service.setBillingGateEnabled(false)

        let state = service.currentState(now: date("2026-07-25"))

        #if INTERNAL_BUILD
        XCTAssertFalse(state.billingGateEnabled)
        XCTAssertTrue(state.allowsGatewayControl)
        XCTAssertEqual(state.title, "管理员已关闭收费")
        #else
        XCTAssertTrue(state.billingGateEnabled)
        XCTAssertFalse(state.allowsGatewayControl)
        XCTAssertEqual(state.title, "试用已结束")
        #endif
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

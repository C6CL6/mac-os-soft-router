import Foundation
import XCTest
@testable import MacMiniVPNGatewayApp

final class LicensePersistenceTests: XCTestCase {
    func testMachineCodeIsStableAndDoesNotExposePlatformUUID() {
        let uuid = "12345678-1234-1234-1234-123456789ABC"

        let first = MachineIdentity.code(fromPlatformUUID: uuid)
        let second = MachineIdentity.code(fromPlatformUUID: uuid.lowercased())

        XCTAssertEqual(first, second)
        XCTAssertTrue(first.hasPrefix("MOSR-MAC-"))
        XCTAssertEqual(first.split(separator: "-").count, 8)
        XCTAssertFalse(first.contains("12345678"))
    }

    func testKeychainPersistenceRoundTripsTrialAndLicense() throws {
        let service = "com.a-tube.mac-mini-vpn-gateway.tests.\(UUID().uuidString)"
        let machineCode = "MOSR-MAC-AAAA-BBBB-CCCC-DDDD-EEEE-FFFF"
        let first = KeychainLicensePersistence(service: service, machineCode: machineCode)
        defer { first.removeAll() }
        let trialStart = Date(timeIntervalSince1970: 1_752_105_600)

        first.trialStartDate = trialStart
        first.licenseKey = "MOSR2.payload.signature"
        let restored = KeychainLicensePersistence(service: service, machineCode: machineCode)

        XCTAssertEqual(restored.trialStartDate, trialStart)
        XCTAssertEqual(restored.licenseKey, "MOSR2.payload.signature")
    }
}

import CryptoKit
import XCTest
@testable import LicenseCore

final class LicenseCodecTests: XCTestCase {
    func testSignedLicenseRoundTrips() throws {
        let privateKey = P256.Signing.PrivateKey()
        let payload = SignedLicensePayload(
            licenseID: "license-1",
            machineCode: "MOSR-MAC-AAAA-BBBB-CCCC-DDDD-EEEE-FFFF",
            plan: .quarter,
            issuedAt: 1_752_537_600,
            expiresAt: 1_761_177_599
        )

        let key = try LicenseCodec.sign(payload, privateKey: privateKey)
        let decoded = try LicenseCodec.verify(key, publicKey: privateKey.publicKey)

        XCTAssertEqual(decoded, payload)
        XCTAssertTrue(key.hasPrefix("MOSR2."))
    }

    func testTamperedLicenseIsRejected() throws {
        let privateKey = P256.Signing.PrivateKey()
        let payload = SignedLicensePayload(
            licenseID: "license-2",
            machineCode: "MOSR-MAC-AAAA-BBBB-CCCC-DDDD-EEEE-FFFF",
            plan: .month,
            issuedAt: 1_752_537_600,
            expiresAt: 1_756_425_599
        )
        let key = try LicenseCodec.sign(payload, privateKey: privateKey)
        var parts = key.split(separator: ".").map(String.init)
        let index = parts[1].index(parts[1].startIndex, offsetBy: parts[1].count / 2)
        parts[1].replaceSubrange(index...index, with: parts[1][index] == "A" ? "B" : "A")
        let tampered = parts.joined(separator: ".")

        XCTAssertThrowsError(try LicenseCodec.verify(tampered, publicKey: privateKey.publicKey))
    }

    func testLegacyLicenseIsRejected() {
        let publicKey = P256.Signing.PrivateKey().publicKey

        XCTAssertThrowsError(try LicenseCodec.verify("MOSR-QUARTER-20261013-AAAAAAAAAA", publicKey: publicKey)) { error in
            XCTAssertEqual(error as? LicenseCodecError, .legacyLicenseUnsupported)
        }
    }

    func testAuthorizationRequestRoundTrips() throws {
        let request = LicenseRequestPayload(
            machineCode: "MOSR-MAC-AAAA-BBBB-CCCC-DDDD-EEEE-FFFF",
            requestedAt: 1_752_537_600,
            trialStartAt: 1_752_105_600,
            trialDaysUsed: 5,
            trialDaysRemaining: 10,
            currentLicense: nil
        )

        let encoded = try LicenseCodec.encodeRequest(request)
        let decoded = try LicenseCodec.decodeRequest(encoded)

        XCTAssertEqual(decoded, request)
        XCTAssertTrue(encoded.hasPrefix("MOSRREQ1."))
    }
}

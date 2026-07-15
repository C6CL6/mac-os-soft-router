import CryptoKit
import XCTest
@testable import LicenseIssuerCore

final class IssuerKeySecurityTests: XCTestCase {
    func testEncryptedBackupRestoresSamePrivateKey() throws {
        let privateKey = P256.Signing.PrivateKey()

        let backup = try IssuerKeyBackup.create(privateKey: privateKey)
        let restored = try IssuerKeyBackup.restore(data: backup.data, recoveryCode: backup.recoveryCode)

        XCTAssertEqual(restored.rawRepresentation, privateKey.rawRepresentation)
        XCTAssertFalse(String(data: backup.data, encoding: .utf8)?.contains(privateKey.rawRepresentation.base64EncodedString()) == true)
    }

    func testIssuerPrivateKeyRoundTripsThroughKeychain() throws {
        let service = "com.a-tube.mac-mini-vpn-gateway.issuer.tests.\(UUID().uuidString)"
        let store = IssuerKeyStore(service: service)
        defer { store.remove() }
        let privateKey = P256.Signing.PrivateKey()

        try store.save(privateKey)
        let restored = try IssuerKeyStore(service: service).load()

        XCTAssertEqual(restored?.rawRepresentation, privateKey.rawRepresentation)
    }

    func testIssuerLedgerRoundTripsThroughKeychain() throws {
        let service = "com.a-tube.mac-mini-vpn-gateway.issuer.ledger.tests.\(UUID().uuidString)"
        let store = IssuerLedgerStore(service: service)
        let machineCode = "MOSR-MAC-AAAA-BBBB-CCCC-DDDD-EEEE-FFFF"
        defer { store.remove(machineCode: machineCode) }
        let record = IssuerLedgerRecord(machineCode: machineCode, latestExpiry: 123_456, firstIssuedAt: 100_000)

        try store.save(record)
        XCTAssertEqual(try IssuerLedgerStore(service: service).load(machineCode: machineCode), record)
    }
}

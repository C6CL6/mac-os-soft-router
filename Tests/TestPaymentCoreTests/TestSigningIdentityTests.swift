import CryptoKit
import Foundation
import XCTest
@testable import LicenseIssuerCore
@testable import TestPaymentCore

final class TestSigningIdentityTests: XCTestCase {
    func testServiceNameIsIsolatedFromProduction() {
        XCTAssertEqual(TestSigningIdentity.defaultService, "com.a-tube.mac-mini-vpn-gateway.issuer.test-payment")
        XCTAssertNotEqual(TestSigningIdentity.defaultService, "com.a-tube.mac-mini-vpn-gateway.issuer")
    }

    func testSetupCreatesRestorableEncryptedBackupAndPublicSource() throws {
        let service = "com.a-tube.mac-mini-vpn-gateway.issuer.test-payment.tests.\(UUID().uuidString)"
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appending(path: ".build/test-payment-key-\(UUID().uuidString)")
        defer {
            IssuerKeyStore(service: service).remove()
            try? FileManager.default.removeItem(at: root)
        }
        let backupURL = root.appending(path: "test-private.backup")
        let recoveryURL = root.appending(path: "test-recovery.txt")
        let sourceURL = root.appending(path: "TestLicensePublicKey.swift")

        try TestSigningIdentity.setup(
            service: service,
            backupURL: backupURL,
            recoveryCodeURL: recoveryURL,
            publicKeySourceURL: sourceURL
        )

        let stored = try XCTUnwrap(try IssuerKeyStore(service: service).load())
        let backupData = try Data(contentsOf: backupURL)
        let recoveryCode = try String(contentsOf: recoveryURL, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let restored = try IssuerKeyBackup.restore(data: backupData, recoveryCode: recoveryCode)
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        XCTAssertEqual(restored.rawRepresentation, stored.rawRepresentation)
        XCTAssertFalse(String(data: backupData, encoding: .utf8)?.contains(stored.rawRepresentation.base64EncodedString()) == true)
        XCTAssertTrue(source.contains(stored.publicKey.x963Representation.base64EncodedString()))
        XCTAssertEqual((try FileManager.default.attributesOfItem(atPath: backupURL.path)[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        XCTAssertEqual((try FileManager.default.attributesOfItem(atPath: recoveryURL.path)[.posixPermissions] as? NSNumber)?.intValue, 0o600)
    }

    func testSetupRefusesToOverwriteExistingKey() throws {
        let service = "com.a-tube.mac-mini-vpn-gateway.issuer.test-payment.tests.\(UUID().uuidString)"
        let store = IssuerKeyStore(service: service)
        defer { store.remove() }
        try store.save(P256.Signing.PrivateKey())
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appending(path: ".build/no-overwrite")

        XCTAssertThrowsError(
            try TestSigningIdentity.setup(
                service: service,
                backupURL: root.appending(path: "backup"),
                recoveryCodeURL: root.appending(path: "recovery"),
                publicKeySourceURL: root.appending(path: "source")
            )
        )
    }
}

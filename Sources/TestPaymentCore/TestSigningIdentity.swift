import CryptoKit
import Foundation
import LicenseIssuerCore

public enum TestSigningIdentityError: LocalizedError {
    case keyAlreadyExists
    case keyMissing

    public var errorDescription: String? {
        switch self {
        case .keyAlreadyExists: return "测试签名私钥已经存在，拒绝覆盖。"
        case .keyMissing: return "测试签名私钥不存在，请先运行测试密钥初始化脚本。"
        }
    }
}

public enum TestSigningIdentity {
    public static let defaultService = "com.a-tube.mac-mini-vpn-gateway.issuer.test-payment"

    public static func loadOrThrow(service: String = defaultService) throws -> P256.Signing.PrivateKey {
        guard let key = try IssuerKeyStore(service: service).load() else {
            throw TestSigningIdentityError.keyMissing
        }
        return key
    }

    public static func setup(
        service: String = defaultService,
        backupURL: URL,
        recoveryCodeURL: URL,
        publicKeySourceURL: URL
    ) throws {
        let store = IssuerKeyStore(service: service)
        guard try store.load() == nil else { throw TestSigningIdentityError.keyAlreadyExists }

        let key = P256.Signing.PrivateKey()
        let backup = try IssuerKeyBackup.create(privateKey: key)
        try FileManager.default.createDirectory(at: backupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: publicKeySourceURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try backup.data.write(to: backupURL, options: .atomic)
        try Data((backup.recoveryCode + "\n").utf8).write(to: recoveryCodeURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backupURL.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: recoveryCodeURL.path)

        let publicKey = key.publicKey.x963Representation.base64EncodedString()
        let source = """
        import CryptoKit
        import Foundation

        #if TEST_PAYMENT
        enum TestLicensePublicKey {
            private static let x963Base64 = "\(publicKey)"

            static let publicKey = try! P256.Signing.PublicKey(
                x963Representation: Data(base64Encoded: x963Base64)!
            )
        }
        #endif
        """
        try Data((source + "\n").utf8).write(to: publicKeySourceURL, options: .atomic)
        try store.save(key)
    }
}

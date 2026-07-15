import CryptoKit
import Foundation
import Security

public struct IssuerKeyBackupResult {
    public let data: Data
    public let recoveryCode: String
}

public enum IssuerKeyBackupError: LocalizedError {
    case invalidBackup
    case invalidRecoveryCode

    public var errorDescription: String? {
        switch self {
        case .invalidBackup: return "私钥备份格式无效或已经损坏。"
        case .invalidRecoveryCode: return "恢复码不正确。"
        }
    }
}

public enum IssuerKeyBackup {
    private struct Envelope: Codable {
        let version: Int
        let publicKey: String
        let sealedPrivateKey: String
    }

    public static func create(privateKey: P256.Signing.PrivateKey) throws -> IssuerKeyBackupResult {
        let recoveryKey = SymmetricKey(size: .bits256)
        let sealed = try AES.GCM.seal(privateKey.rawRepresentation, using: recoveryKey)
        guard let combined = sealed.combined else { throw IssuerKeyBackupError.invalidBackup }
        let recoveryData = recoveryKey.withUnsafeBytes { Data($0) }
        let envelope = Envelope(
            version: 1,
            publicKey: privateKey.publicKey.x963Representation.base64EncodedString(),
            sealedPrivateKey: combined.base64EncodedString()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return IssuerKeyBackupResult(
            data: try encoder.encode(envelope),
            recoveryCode: base64URL(recoveryData)
        )
    }

    public static func restore(data: Data, recoveryCode: String) throws -> P256.Signing.PrivateKey {
        guard let recoveryData = decodeBase64URL(recoveryCode), recoveryData.count == 32 else {
            throw IssuerKeyBackupError.invalidRecoveryCode
        }
        let envelope: Envelope
        do {
            envelope = try JSONDecoder().decode(Envelope.self, from: data)
        } catch {
            throw IssuerKeyBackupError.invalidBackup
        }
        guard envelope.version == 1,
              let combined = Data(base64Encoded: envelope.sealedPrivateKey),
              let sealed = try? AES.GCM.SealedBox(combined: combined),
              let raw = try? AES.GCM.open(sealed, using: SymmetricKey(data: recoveryData)),
              let privateKey = try? P256.Signing.PrivateKey(rawRepresentation: raw),
              privateKey.publicKey.x963Representation.base64EncodedString() == envelope.publicKey
        else {
            throw IssuerKeyBackupError.invalidRecoveryCode
        }
        return privateKey
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func decodeBase64URL(_ value: String) -> Data? {
        var base64 = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        return Data(base64Encoded: base64)
    }
}

public enum IssuerKeyStoreError: LocalizedError {
    case keychain(OSStatus)
    case invalidPrivateKey

    public var errorDescription: String? {
        switch self {
        case .keychain(let status): return "钥匙串操作失败（\(status)）。"
        case .invalidPrivateKey: return "钥匙串中的签发私钥无效。"
        }
    }
}

public final class IssuerKeyStore {
    private let service: String
    private let account = "p256-license-signing-private-key"

    public init(service: String = "com.a-tube.mac-mini-vpn-gateway.issuer") {
        self.service = service
    }

    public func load() throws -> P256.Signing.PrivateKey? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw IssuerKeyStoreError.keychain(status)
        }
        guard let key = try? P256.Signing.PrivateKey(rawRepresentation: data) else {
            throw IssuerKeyStoreError.invalidPrivateKey
        }
        return key
    }

    public func save(_ key: P256.Signing.PrivateKey) throws {
        let attributes = [kSecValueData as String: key.rawRepresentation]
        let status = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw IssuerKeyStoreError.keychain(status) }
        var addition = baseQuery
        addition[kSecValueData as String] = key.rawRepresentation
        addition[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let addStatus = SecItemAdd(addition as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw IssuerKeyStoreError.keychain(addStatus) }
    }

    public func remove() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

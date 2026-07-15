import Foundation
import Security

public struct IssuerLedgerRecord: Codable, Equatable {
    public let machineCode: String
    public let latestExpiry: Int64
    public let firstIssuedAt: Int64

    public init(machineCode: String, latestExpiry: Int64, firstIssuedAt: Int64) {
        self.machineCode = machineCode
        self.latestExpiry = latestExpiry
        self.firstIssuedAt = firstIssuedAt
    }
}

public final class IssuerLedgerStore {
    private let service: String

    public init(service: String = "com.a-tube.mac-mini-vpn-gateway.issuer.ledger") {
        self.service = service
    }

    public func load(machineCode: String) throws -> IssuerLedgerRecord? {
        var query = baseQuery(machineCode: machineCode)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw IssuerKeyStoreError.keychain(status)
        }
        return try JSONDecoder().decode(IssuerLedgerRecord.self, from: data)
    }

    public func save(_ record: IssuerLedgerRecord) throws {
        let data = try JSONEncoder().encode(record)
        let query = baseQuery(machineCode: record.machineCode)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw IssuerKeyStoreError.keychain(status) }
        var addition = query
        addition[kSecValueData as String] = data
        addition[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let addStatus = SecItemAdd(addition as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw IssuerKeyStoreError.keychain(addStatus) }
    }

    public func remove(machineCode: String) {
        SecItemDelete(baseQuery(machineCode: machineCode) as CFDictionary)
    }

    private func baseQuery(machineCode: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: machineCode
        ]
    }
}

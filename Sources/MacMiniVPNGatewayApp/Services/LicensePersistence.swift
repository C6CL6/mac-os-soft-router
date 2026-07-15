import Foundation
import Security

protocol LicensePersistence: AnyObject {
    var trialStartDate: Date? { get set }
    var licenseKey: String? { get set }
}

final class InMemoryLicensePersistence: LicensePersistence {
    var trialStartDate: Date?
    var licenseKey: String?

    init(trialStartDate: Date? = nil, licenseKey: String? = nil) {
        self.trialStartDate = trialStartDate
        self.licenseKey = licenseKey
    }
}

final class KeychainLicensePersistence: LicensePersistence {
    private let service: String
    private let machineCode: String

    init(service: String = "com.a-tube.mac-mini-vpn-gateway.license", machineCode: String) {
        self.service = service
        self.machineCode = machineCode
    }

    var trialStartDate: Date? {
        get {
            guard let value = read(account: "\(machineCode).trial-start"), let timestamp = TimeInterval(value) else {
                return nil
            }
            return Date(timeIntervalSince1970: timestamp)
        }
        set {
            write(newValue.map { String($0.timeIntervalSince1970) }, account: "\(machineCode).trial-start")
        }
    }

    var licenseKey: String? {
        get { read(account: "\(machineCode).license-key") }
        set { write(newValue, account: "\(machineCode).license-key") }
    }

    func removeAll() {
        delete(account: "\(machineCode).trial-start")
        delete(account: "\(machineCode).license-key")
    }

    private func read(account: String) -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private func write(_ value: String?, account: String) {
        guard let value else {
            delete(account: account)
            return
        }
        let data = Data(value.utf8)
        let query = baseQuery(account: account)
        let attributes = [kSecValueData as String: data]
        if SecItemUpdate(query as CFDictionary, attributes as CFDictionary) == errSecItemNotFound {
            var addition = query
            addition[kSecValueData as String] = data
            addition[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(addition as CFDictionary, nil)
        }
    }

    private func delete(account: String) {
        SecItemDelete(baseQuery(account: account) as CFDictionary)
    }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

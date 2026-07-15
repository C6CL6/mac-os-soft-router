import Foundation
import Security

struct PendingPayment: Codable, Equatable {
    let orderID: String
    let statusToken: String
    let checkoutURL: URL
}

protocol PendingPaymentPersistence: AnyObject {
    var pendingPayment: PendingPayment? { get set }
    func removePendingPayment()
}

final class InMemoryPendingPaymentPersistence: PendingPaymentPersistence {
    var pendingPayment: PendingPayment?

    func removePendingPayment() {
        pendingPayment = nil
    }
}

final class KeychainPendingPaymentPersistence: PendingPaymentPersistence {
    static let defaultService = "com.a-tube.mac-mini-vpn-gateway.payment.alipay-sandbox"

    private let service: String
    private let account = "pending-payment"
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(service: String = KeychainPendingPaymentPersistence.defaultService) {
        self.service = service
    }

    var pendingPayment: PendingPayment? {
        get {
            var query = baseQuery
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
                  let data = result as? Data
            else {
                return nil
            }
            return try? decoder.decode(PendingPayment.self, from: data)
        }
        set {
            guard let newValue, let data = try? encoder.encode(newValue) else {
                removePendingPayment()
                return
            }
            let status = SecItemUpdate(baseQuery as CFDictionary, [kSecValueData as String: data] as CFDictionary)
            guard status == errSecItemNotFound else { return }
            var addition = baseQuery
            addition[kSecValueData as String] = data
            addition[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(addition as CFDictionary, nil)
        }
    }

    func removePendingPayment() {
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

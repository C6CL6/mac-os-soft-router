import Foundation
import XCTest
@testable import MacMiniVPNGatewayApp

final class PendingPaymentPersistenceTests: XCTestCase {
    func testDefaultServiceIsIsolatedForAlipaySandbox() {
        XCTAssertEqual(
            KeychainPendingPaymentPersistence.defaultService,
            "com.a-tube.mac-mini-vpn-gateway.payment.alipay-sandbox"
        )
    }

    func testKeychainPersistenceRoundTripsPendingOrderCredentials() throws {
        let service = "com.a-tube.mac-mini-vpn-gateway.tests.pending-payment.\(UUID().uuidString)"
        let expected = PendingPayment(
            orderID: "order-1",
            statusToken: "status-token-1",
            checkoutURL: try XCTUnwrap(URL(string: "https://payments.example.com/checkout/order-1"))
        )
        let first = KeychainPendingPaymentPersistence(service: service)
        defer { first.removePendingPayment() }

        first.pendingPayment = expected
        let restored = KeychainPendingPaymentPersistence(service: service)

        XCTAssertEqual(restored.pendingPayment, expected)
    }
}

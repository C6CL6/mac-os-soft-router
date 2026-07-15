import CryptoKit
import XCTest
@testable import LicenseCore
@testable import MockPaymentServer
@testable import TestPaymentCore

final class RequestRouterTests: XCTestCase {
    private let machineCode = "MOSR-MAC-AAAA-BBBB-CCCC-DDDD-EEEE-FFFF"

    func testHealthAndCreateOrderRoutesReturnJSON() async throws {
        let router = try makeRouter()
        let health = await router.handle(HTTPRequest(method: "GET", path: "/health"))
        XCTAssertEqual(health.statusCode, 200)

        let create = await router.handle(
            HTTPRequest(method: "POST", path: "/api/v1/orders", headers: ["content-type": "application/json"], body: try JSONEncoder().encode(createRequest()))
        )
        let response = try JSONDecoder().decode(CreatePaymentOrderResponse.self, from: create.body)

        XCTAssertEqual(create.statusCode, 201)
        XCTAssertEqual(response.priceText, "19.8 元")
        XCTAssertEqual(response.checkoutURL.absoluteString, "http://127.0.0.1:8787/checkout/order-1")
        XCTAssertEqual(create.headers["Cache-Control"], "no-store")
    }

    func testCheckoutEscapesValuesAndActionsRedirect() async throws {
        let router = try makeRouter()
        let created = try await createOrder(router)
        let checkout = await router.handle(HTTPRequest(method: "GET", path: "/checkout/\(created.orderID)"))
        let html = String(decoding: checkout.body, as: UTF8.self)

        XCTAssertEqual(checkout.statusCode, 200)
        XCTAssertTrue(html.contains("90 天"))
        XCTAssertTrue(html.contains("19.8 元"))
        XCTAssertFalse(html.contains(machineCode))
        XCTAssertTrue(html.contains("FFFF"))

        let action = await router.handle(HTTPRequest(method: "POST", path: "/checkout/\(created.orderID)/success"))
        XCTAssertEqual(action.statusCode, 303)
        XCTAssertEqual(action.headers["Location"], "/checkout/\(created.orderID)")

        let status = await router.handle(HTTPRequest(method: "GET", path: "/api/v1/orders/\(created.orderID)"))
        let decoded = try JSONDecoder().decode(PaymentOrderStatusResponse.self, from: status.body)
        XCTAssertEqual(decoded.status, .licensed)
        XCTAssertTrue(decoded.licenseKey?.hasPrefix("MOSR2.") == true)
    }

    func testMalformedUnknownAndUnsupportedRequestsHaveExplicitStatusCodes() async throws {
        let router = try makeRouter()
        let malformed = await router.handle(HTTPRequest(method: "POST", path: "/api/v1/orders", body: Data("{".utf8)))
        let unknown = await router.handle(HTTPRequest(method: "GET", path: "/api/v1/orders/missing"))
        let method = await router.handle(HTTPRequest(method: "DELETE", path: "/health"))

        XCTAssertEqual(malformed.statusCode, 400)
        XCTAssertEqual(unknown.statusCode, 404)
        XCTAssertEqual(method.statusCode, 405)
    }

    private func makeRouter() throws -> RequestRouter {
        let service = try TestPaymentService(
            store: InMemoryTestPaymentStore(),
            privateKey: P256.Signing.PrivateKey(),
            baseURL: URL(string: "http://127.0.0.1:8787")!,
            clock: { Date(timeIntervalSince1970: 1_768_348_800) },
            idGenerator: { "order-1" }
        )
        return RequestRouter(service: service)
    }

    private func createOrder(_ router: RequestRouter) async throws -> CreatePaymentOrderResponse {
        let response = await router.handle(
            HTTPRequest(method: "POST", path: "/api/v1/orders", body: try JSONEncoder().encode(createRequest()))
        )
        return try JSONDecoder().decode(CreatePaymentOrderResponse.self, from: response.body)
    }

    private func createRequest() throws -> CreatePaymentOrderRequest {
        let date = Date(timeIntervalSince1970: 1_768_348_800)
        let request = try LicenseCodec.encodeRequest(
            LicenseRequestPayload(
                machineCode: machineCode,
                requestedAt: Int64(date.timeIntervalSince1970),
                trialStartAt: Int64(date.addingTimeInterval(-2 * 86_400).timeIntervalSince1970),
                trialDaysUsed: 2,
                trialDaysRemaining: 13,
                currentLicense: nil
            )
        )
        return CreatePaymentOrderRequest(
            authorizationRequest: request,
            plan: .quarter,
            appVersion: "1.1.0-test",
            clientRequestID: "request-1"
        )
    }
}

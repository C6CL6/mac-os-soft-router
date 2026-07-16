import Foundation
import XCTest
@testable import LicenseCore
@testable import MacMiniVPNGatewayApp

final class PaymentClientTests: XCTestCase {
    override func tearDown() {
        URLProtocolStub.handler = nil
        super.tearDown()
    }

    func testCreateOrderPostsTypedJSONWithoutAmount() async throws {
        let expected = CreatePaymentOrderResponse(
            orderID: "order-1",
            checkoutURL: URL(string: "http://127.0.0.1:8787/checkout/order-1")!,
            statusToken: "status-token-1",
            planName: "90 天",
            priceText: "19.8 元",
            status: .pending
        )
        URLProtocolStub.handler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            #if ALIPAY_SANDBOX_PAYMENT
            XCTAssertEqual(request.url?.path, "/api/v1/vpn-payment/orders")
            #else
            XCTAssertEqual(request.url?.path, "/api/v1/orders")
            #endif
            let body = try self.requestBody(request)
            XCTAssertFalse(String(decoding: body, as: UTF8.self).contains("amount"))
            XCTAssertEqual(try JSONDecoder().decode(CreatePaymentOrderRequest.self, from: body).plan, .quarter)
            return (HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: nil, headerFields: nil)!, try JSONEncoder().encode(expected))
        }
        let client = PaymentClient(session: makeSession())
        let request = CreatePaymentOrderRequest(authorizationRequest: "MOSRREQ1.data", plan: .quarter, appVersion: "test", clientRequestID: "request-1")

        let actual = try await client.createOrder(request)
        XCTAssertEqual(actual, expected)
    }

    func testFetchStatusUsesOrderPathAndBearerToken() async throws {
        let expected = PaymentOrderStatusResponse(
            orderID: "order-1",
            status: .licensed,
            machineCode: "MOSR-MAC-AAAA-BBBB-CCCC-DDDD-EEEE-FFFF",
            plan: .month,
            message: "完成",
            licenseKey: "MOSR2.payload.signature",
            licenseExpiresAt: 123
        )
        URLProtocolStub.handler = { request in
            #if ALIPAY_SANDBOX_PAYMENT
            XCTAssertEqual(request.url?.path, "/api/v1/vpn-payment/orders/order-1")
            #else
            XCTAssertEqual(request.url?.path, "/api/v1/orders/order-1")
            #endif
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer status-token-1")
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, try JSONEncoder().encode(expected))
        }

        let actual = try await PaymentClient(session: makeSession()).fetchStatus(orderID: "order-1", statusToken: "status-token-1")
        XCTAssertEqual(actual, expected)
    }

    func testProductionLikeHTTPURLIsRejectedBeforeRequest() async throws {
        let client = PaymentClient(baseURL: URL(string: "http://payments.example.com")!, session: makeSession())

        do {
            _ = try await client.createOrder(
                CreatePaymentOrderRequest(
                    authorizationRequest: "MOSRREQ1.data",
                    plan: .quarter,
                    appVersion: "test",
                    clientRequestID: "request-1"
                )
            )
            XCTFail("Expected insecure cloud URL error")
        } catch {
            XCTAssertEqual(error.localizedDescription, "云端支付服务地址必须使用 HTTPS，请检查应用配置后重试。")
        }
    }

    func testServerErrorReturnsActionableMessage() async throws {
        URLProtocolStub.handler = { request in
            let body = try JSONEncoder().encode(["error": "找不到该测试订单。"])
            return (HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!, body)
        }

        do {
            _ = try await PaymentClient(session: makeSession()).fetchStatus(orderID: "missing", statusToken: "token")
            XCTFail("Expected server error")
        } catch {
            XCTAssertEqual(error.localizedDescription, "找不到该测试订单。")
        }
    }

    @MainActor
    func testPurchasePollsAndAutomaticallyActivates() async throws {
        let client = PaymentClientFake(
            createResponse: CreatePaymentOrderResponse(
                orderID: "order-1",
                checkoutURL: URL(string: "http://127.0.0.1:8787/checkout/order-1")!,
                statusToken: "status-token-1",
                planName: "90 天",
                priceText: "19.8 元",
                status: .pending
            ),
            statuses: [
                PaymentOrderStatusResponse(orderID: "order-1", status: .pending, machineCode: "machine", plan: .quarter, message: "等待"),
                PaymentOrderStatusResponse(orderID: "order-1", status: .licensed, machineCode: "machine", plan: .quarter, message: "完成", licenseKey: "signed-license")
            ]
        )
        var activated: String?
        var opened: URL?
        let store = TestPaymentPurchaseStore(
            client: client,
            machineCode: "machine",
            authorizationRequest: { "request" },
            activate: { activated = $0 },
            openURL: { opened = $0 },
            sleep: { _ in },
            maxPollAttempts: 3,
            pendingPaymentPersistence: InMemoryPendingPaymentPersistence()
        )

        await store.performPurchase(plan: .quarter)

        XCTAssertEqual(store.phase, .activated)
        XCTAssertEqual(activated, "signed-license")
        XCTAssertEqual(opened?.path, "/checkout/order-1")
        XCTAssertNil(store.pendingOrderID)
    }

    @MainActor
    func testPurchaseContinuesPollingWhenPaidAndActivatesOnlyOnceWhenLicensed() async throws {
        let client = PaymentClientFake(
            createResponse: CreatePaymentOrderResponse(
                orderID: "order-1",
                checkoutURL: URL(string: "https://payments.example.com/checkout/order-1")!,
                statusToken: "status-token-1",
                planName: "90 天",
                priceText: "19.8 元",
                status: .pending
            ),
            statuses: [
                PaymentOrderStatusResponse(orderID: "order-1", status: .paid, machineCode: "machine", plan: .quarter, message: "付款已确认，正在签发授权。"),
                PaymentOrderStatusResponse(orderID: "order-1", status: .licensed, machineCode: "machine", plan: .quarter, message: "完成", licenseKey: "signed-license"),
                PaymentOrderStatusResponse(orderID: "order-1", status: .licensed, machineCode: "machine", plan: .quarter, message: "完成", licenseKey: "signed-license")
            ]
        )
        var activationCount = 0
        let store = TestPaymentPurchaseStore(
            client: client,
            machineCode: "machine",
            authorizationRequest: { "request" },
            activate: { _ in activationCount += 1 },
            openURL: { _ in },
            sleep: { _ in },
            maxPollAttempts: 3,
            pendingPaymentPersistence: InMemoryPendingPaymentPersistence()
        )

        await store.performPurchase(plan: .quarter)

        XCTAssertEqual(store.phase, .activated)
        XCTAssertEqual(activationCount, 1)
        XCTAssertEqual(client.statusTokens, ["status-token-1", "status-token-1"])
    }

    @MainActor
    func testPurchaseReportsFailureAndTimeoutWithoutActivation() async throws {
        let failedClient = PaymentClientFake(
            createResponse: CreatePaymentOrderResponse(orderID: "failed", checkoutURL: URL(string: "http://127.0.0.1:8787/checkout/failed")!, statusToken: "status-token", planName: "10 天", priceText: "4.8 元", status: .pending),
            statuses: [PaymentOrderStatusResponse(orderID: "failed", status: .failed, machineCode: "machine", plan: .ten, message: "付款失败")]
        )
        var activationCount = 0
        let store = TestPaymentPurchaseStore(
            client: failedClient,
            machineCode: "machine",
            authorizationRequest: { "request" },
            activate: { _ in activationCount += 1 },
            openURL: { _ in },
            sleep: { _ in },
            maxPollAttempts: 1,
            pendingPaymentPersistence: InMemoryPendingPaymentPersistence()
        )
        await store.performPurchase(plan: .ten)

        XCTAssertEqual(store.phase, .failed)
        XCTAssertEqual(activationCount, 0)
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        return URLSession(configuration: configuration)
    }

    private func requestBody(_ request: URLRequest) throws -> Data {
        if let body = request.httpBody { return body }
        let stream = try XCTUnwrap(request.httpBodyStream)
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count >= 0 else { throw stream.streamError ?? PaymentClientError.invalidResponse }
            if count == 0 { break }
            data.append(contentsOf: buffer.prefix(count))
        }
        return data
    }
}

private final class URLProtocolStub: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            let (response, data) = try Self.handler!(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
    override func stopLoading() {}
}

private final class PaymentClientFake: PaymentClientProtocol {
    let createResponse: CreatePaymentOrderResponse
    var statuses: [PaymentOrderStatusResponse]
    private(set) var statusTokens: [String] = []

    init(createResponse: CreatePaymentOrderResponse, statuses: [PaymentOrderStatusResponse]) {
        self.createResponse = createResponse
        self.statuses = statuses
    }

    func createOrder(_ request: CreatePaymentOrderRequest) async throws -> CreatePaymentOrderResponse { createResponse }
    func fetchStatus(orderID: String, statusToken: String) async throws -> PaymentOrderStatusResponse {
        statusTokens.append(statusToken)
        if statuses.count > 1 { return statuses.removeFirst() }
        return statuses[0]
    }
}

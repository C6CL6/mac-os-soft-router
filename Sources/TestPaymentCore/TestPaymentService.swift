import CryptoKit
import Foundation
import LicenseCore
import LicenseIssuerCore

public enum TestPaymentServiceError: LocalizedError, Equatable {
    case invalidRequest
    case unknownOrder
    case orderNotPayable(PaymentOrderStatus)

    public var errorDescription: String? {
        switch self {
        case .invalidRequest: return "授权申请无效。"
        case .unknownOrder: return "找不到该测试订单。"
        case .orderNotPayable(let status): return "订单当前状态为 \(status.rawValue)，不能模拟付款。"
        }
    }
}

public actor TestPaymentService {
    private let store: TestPaymentStore
    private let privateKey: P256.Signing.PrivateKey
    private let baseURL: URL
    private let clock: () -> Date
    private let idGenerator: () -> String
    private var snapshot: TestPaymentSnapshot

    public init(
        store: TestPaymentStore,
        privateKey: P256.Signing.PrivateKey,
        baseURL: URL,
        clock: @escaping () -> Date = Date.init,
        idGenerator: @escaping () -> String = { UUID().uuidString.lowercased() }
    ) throws {
        self.store = store
        self.privateKey = privateKey
        self.baseURL = baseURL
        self.clock = clock
        self.idGenerator = idGenerator
        self.snapshot = try store.load()
    }

    public func createOrder(_ request: CreatePaymentOrderRequest) throws -> CreatePaymentOrderResponse {
        if let existing = snapshot.orders.first(where: { $0.clientRequestID == request.clientRequestID }) {
            return createResponse(existing)
        }
        guard !request.clientRequestID.isEmpty,
              !request.appVersion.isEmpty,
              let payload = try? LicenseCodec.decodeRequest(request.authorizationRequest)
        else {
            throw TestPaymentServiceError.invalidRequest
        }
        let order = PaymentOrder(
            orderID: idGenerator(),
            clientRequestID: request.clientRequestID,
            authorizationRequest: request.authorizationRequest,
            machineCode: payload.machineCode,
            plan: request.plan,
            appVersion: request.appVersion,
            createdAt: Int64(clock().timeIntervalSince1970)
        )
        snapshot.orders.append(order)
        try store.save(snapshot)
        return createResponse(order)
    }

    public func status(orderID: String) throws -> PaymentOrderStatusResponse {
        let index = try orderIndex(orderID)
        if snapshot.orders[index].status == .pending {
            let age = clock().timeIntervalSince1970 - TimeInterval(snapshot.orders[index].createdAt)
            if age > 600 {
                snapshot.orders[index].status = .expired
                try store.save(snapshot)
            }
        }
        return statusResponse(snapshot.orders[index])
    }

    public func markPaid(orderID: String) throws -> PaymentOrderStatusResponse {
        let index = try orderIndex(orderID)
        if snapshot.orders[index].status == .licensed {
            return statusResponse(snapshot.orders[index])
        }
        _ = try status(orderID: orderID)
        guard snapshot.orders[index].status == .pending else {
            throw TestPaymentServiceError.orderNotPayable(snapshot.orders[index].status)
        }

        let order = snapshot.orders[index]
        let priorRecord = snapshot.ledger[order.machineCode]
        let now = clock()
        let issued = try LicenseIssuance.issue(
            plan: order.plan,
            requestCode: order.authorizationRequest,
            now: now,
            privateKey: privateKey,
            priorRecord: priorRecord
        )
        snapshot.orders[index].status = .licensed
        snapshot.orders[index].licenseKey = issued.licenseKey
        snapshot.orders[index].licenseExpiresAt = issued.payload.expiresAt
        snapshot.ledger[order.machineCode] = IssuerLedgerRecord(
            machineCode: order.machineCode,
            latestExpiry: issued.payload.expiresAt,
            firstIssuedAt: priorRecord?.firstIssuedAt ?? Int64(now.timeIntervalSince1970)
        )
        try store.save(snapshot)
        return statusResponse(snapshot.orders[index])
    }

    public func markFailed(orderID: String) throws -> PaymentOrderStatusResponse {
        try transitionPending(orderID: orderID, to: .failed)
    }

    public func cancel(orderID: String) throws -> PaymentOrderStatusResponse {
        try transitionPending(orderID: orderID, to: .cancelled)
    }

    private func transitionPending(orderID: String, to status: PaymentOrderStatus) throws -> PaymentOrderStatusResponse {
        let index = try orderIndex(orderID)
        guard snapshot.orders[index].status == .pending else {
            throw TestPaymentServiceError.orderNotPayable(snapshot.orders[index].status)
        }
        snapshot.orders[index].status = status
        try store.save(snapshot)
        return statusResponse(snapshot.orders[index])
    }

    private func orderIndex(_ orderID: String) throws -> Int {
        guard let index = snapshot.orders.firstIndex(where: { $0.orderID == orderID }) else {
            throw TestPaymentServiceError.unknownOrder
        }
        return index
    }

    private func createResponse(_ order: PaymentOrder) -> CreatePaymentOrderResponse {
        CreatePaymentOrderResponse(
            orderID: order.orderID,
            checkoutURL: baseURL.appending(path: "checkout/\(order.orderID)"),
            statusToken: "local-\(order.orderID)",
            planName: order.plan.localizedName,
            priceText: order.plan.priceText,
            status: order.status
        )
    }

    private func statusResponse(_ order: PaymentOrder) -> PaymentOrderStatusResponse {
        PaymentOrderStatusResponse(
            orderID: order.orderID,
            status: order.status,
            machineCode: order.machineCode,
            plan: order.plan,
            message: Self.message(for: order.status),
            licenseKey: order.licenseKey,
            licenseExpiresAt: order.licenseExpiresAt
        )
    }

    private static func message(for status: PaymentOrderStatus) -> String {
        switch status {
        case .pending: return "等待测试付款。"
        case .paid: return "付款已确认，等待测试授权签发。"
        case .licensed: return "付款已确认，测试授权已签发。"
        case .failed: return "模拟付款失败，可以重新下单。"
        case .cancelled: return "订单已取消。"
        case .expired: return "订单等待超时，请重新下单。"
        }
    }
}

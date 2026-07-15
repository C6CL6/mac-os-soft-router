import Foundation
import LicenseCore

@MainActor
final class TestPaymentPurchaseStore: ObservableObject {
    enum Phase: Equatable {
        case idle
        case creating
        case waiting
        case activated
        case failed
        case cancelled
        case expired
    }

    @Published var selectedPlan: LicensePlan = .quarter
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var message = ""
    @Published private(set) var checkoutURL: URL?
    @Published private(set) var pendingOrderID: String?

    private let client: PaymentClientProtocol
    private let machineCode: String
    private let authorizationRequest: () -> String
    private let activate: (String) throws -> Void
    private let openURL: (URL) -> Void
    private let sleep: (UInt64) async throws -> Void
    private let maxPollAttempts: Int
    private let pendingPaymentPersistence: PendingPaymentPersistence
    private var purchaseTask: Task<Void, Never>?

    init(
        client: PaymentClientProtocol = PaymentClient(),
        machineCode: String,
        authorizationRequest: @escaping () -> String,
        activate: @escaping (String) throws -> Void,
        openURL: @escaping (URL) -> Void,
        sleep: @escaping (UInt64) async throws -> Void = { try await Task.sleep(nanoseconds: $0) },
        maxPollAttempts: Int = 300,
        pendingPaymentPersistence: PendingPaymentPersistence = KeychainPendingPaymentPersistence()
    ) {
        self.client = client
        self.machineCode = machineCode
        self.authorizationRequest = authorizationRequest
        self.activate = activate
        self.openURL = openURL
        self.sleep = sleep
        self.maxPollAttempts = maxPollAttempts
        self.pendingPaymentPersistence = pendingPaymentPersistence
        if let pendingPayment = pendingPaymentPersistence.pendingPayment {
            pendingOrderID = pendingPayment.orderID
            checkoutURL = pendingPayment.checkoutURL
        }
    }

    func startPurchase() {
        purchaseTask?.cancel()
        let plan = selectedPlan
        purchaseTask = Task { await performPurchase(plan: plan) }
    }

    func performPurchase(plan: LicensePlan) async {
        phase = .creating
        message = creatingMessage
        do {
            let request = CreatePaymentOrderRequest(
                authorizationRequest: authorizationRequest(),
                plan: plan,
                appVersion: "1.1.0-test-payment",
                clientRequestID: UUID().uuidString.lowercased()
            )
            let order = try await client.createOrder(request)
            savePending(order)
            openURL(order.checkoutURL)
            try await poll(orderID: order.orderID, statusToken: order.statusToken)
        } catch is CancellationError {
            phase = .cancelled
            message = "已停止等待付款结果。"
        } catch {
            phase = .failed
            message = error.localizedDescription
        }
    }

    func resumePendingOrder() {
        guard let pendingPayment = pendingPaymentPersistence.pendingPayment else { return }
        purchaseTask?.cancel()
        purchaseTask = Task {
            do {
                try await poll(orderID: pendingPayment.orderID, statusToken: pendingPayment.statusToken)
            } catch {
                phase = .failed
                message = error.localizedDescription
            }
        }
    }

    func reopenCheckout() {
        guard let checkoutURL else { return }
        openURL(checkoutURL)
    }

    func cancelWaiting() {
        purchaseTask?.cancel()
        purchaseTask = nil
        phase = .cancelled
        message = "已停止等待，测试订单本身未被修改。"
    }

    private func poll(orderID: String, statusToken: String) async throws {
        phase = .waiting
        message = waitingMessage
        for _ in 0..<maxPollAttempts {
            try Task.checkCancellation()
            let result = try await client.fetchStatus(orderID: orderID, statusToken: statusToken)
            guard result.machineCode == machineCode else {
                throw PaymentClientError.server("订单机器码与本机不匹配，已拒绝激活。")
            }
            switch result.status {
            case .pending, .paid:
                if result.status == .paid { message = result.message }
                try await sleep(2_000_000_000)
            case .licensed:
                guard let license = result.licenseKey else { throw PaymentClientError.invalidResponse }
                try activate(license)
                phase = .activated
                message = "付款已确认，测试授权已自动激活。"
                clearPending()
                return
            case .failed:
                phase = .failed
                message = result.message
                clearPending()
                return
            case .cancelled:
                phase = .cancelled
                message = result.message
                clearPending()
                return
            case .expired:
                phase = .expired
                message = result.message
                clearPending()
                return
            }
        }
        phase = .expired
        message = "等待付款结果超时，可以重新打开收银台或重新下单。"
    }

    private var creatingMessage: String {
        #if ALIPAY_SANDBOX_PAYMENT
        "正在创建支付宝沙箱订单…"
        #elseif TEST_PAYMENT
        "正在创建测试订单…"
        #else
        "正在创建支付订单…"
        #endif
    }

    private var waitingMessage: String {
        #if ALIPAY_SANDBOX_PAYMENT
        "等待支付宝沙箱付款结果…"
        #elseif TEST_PAYMENT
        "等待浏览器中的测试付款结果…"
        #else
        "等待浏览器中的付款结果…"
        #endif
    }

    private func savePending(_ order: CreatePaymentOrderResponse) {
        pendingOrderID = order.orderID
        checkoutURL = order.checkoutURL
        pendingPaymentPersistence.pendingPayment = PendingPayment(
            orderID: order.orderID,
            statusToken: order.statusToken,
            checkoutURL: order.checkoutURL
        )
    }

    private func clearPending() {
        pendingOrderID = nil
        checkoutURL = nil
        pendingPaymentPersistence.removePendingPayment()
    }
}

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
    private let defaults: UserDefaults
    private let orderIDKey = "testPayment.pendingOrderID"
    private let checkoutURLKey = "testPayment.checkoutURL"
    private var purchaseTask: Task<Void, Never>?

    init(
        client: PaymentClientProtocol = PaymentClient(),
        machineCode: String,
        authorizationRequest: @escaping () -> String,
        activate: @escaping (String) throws -> Void,
        openURL: @escaping (URL) -> Void,
        sleep: @escaping (UInt64) async throws -> Void = { try await Task.sleep(nanoseconds: $0) },
        maxPollAttempts: Int = 300,
        defaults: UserDefaults = .standard
    ) {
        self.client = client
        self.machineCode = machineCode
        self.authorizationRequest = authorizationRequest
        self.activate = activate
        self.openURL = openURL
        self.sleep = sleep
        self.maxPollAttempts = maxPollAttempts
        self.defaults = defaults
        pendingOrderID = defaults.string(forKey: orderIDKey)
        checkoutURL = defaults.string(forKey: checkoutURLKey).flatMap(URL.init(string:))
    }

    func startPurchase() {
        purchaseTask?.cancel()
        let plan = selectedPlan
        purchaseTask = Task { await performPurchase(plan: plan) }
    }

    func performPurchase(plan: LicensePlan) async {
        phase = .creating
        message = "正在创建测试订单…"
        do {
            let request = CreatePaymentOrderRequest(
                authorizationRequest: authorizationRequest(),
                plan: plan,
                appVersion: "1.1.0-test-payment",
                clientRequestID: UUID().uuidString.lowercased()
            )
            let order = try await client.createOrder(request)
            savePending(orderID: order.orderID, checkoutURL: order.checkoutURL)
            openURL(order.checkoutURL)
            try await poll(orderID: order.orderID)
        } catch is CancellationError {
            phase = .cancelled
            message = "已停止等待付款结果。"
        } catch {
            phase = .failed
            message = error.localizedDescription
        }
    }

    func resumePendingOrder() {
        guard let pendingOrderID else { return }
        purchaseTask?.cancel()
        purchaseTask = Task {
            do {
                try await poll(orderID: pendingOrderID)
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

    private func poll(orderID: String) async throws {
        phase = .waiting
        message = "等待浏览器中的测试付款结果…"
        for _ in 0..<maxPollAttempts {
            try Task.checkCancellation()
            let result = try await client.fetchStatus(orderID: orderID)
            guard result.machineCode == machineCode else {
                throw PaymentClientError.server("订单机器码与本机不匹配，已拒绝激活。")
            }
            switch result.status {
            case .pending:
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

    private func savePending(orderID: String, checkoutURL: URL) {
        pendingOrderID = orderID
        self.checkoutURL = checkoutURL
        defaults.set(orderID, forKey: orderIDKey)
        defaults.set(checkoutURL.absoluteString, forKey: checkoutURLKey)
    }

    private func clearPending() {
        pendingOrderID = nil
        checkoutURL = nil
        defaults.removeObject(forKey: orderIDKey)
        defaults.removeObject(forKey: checkoutURLKey)
    }
}

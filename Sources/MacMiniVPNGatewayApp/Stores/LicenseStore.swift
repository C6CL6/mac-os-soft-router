import Foundation
import AppKit

@MainActor
final class LicenseStore: ObservableObject {
    @Published private(set) var state: LicenseState
    @Published var licenseKeyInput = ""
    @Published var activationMessage: String?
    @Published var activationError: String?

    private let service: LicenseService

    #if ALIPAY_SANDBOX_PAYMENT
    @Published private(set) var alipaySandboxConfigurationError: String?
    private let alipaySandboxPaymentClient: PaymentClientProtocol?

    lazy var alipaySandboxPaymentStore: TestPaymentPurchaseStore? = {
        guard let alipaySandboxPaymentClient else { return nil }
        return TestPaymentPurchaseStore(
            client: alipaySandboxPaymentClient,
            machineCode: state.machineCode,
            authorizationRequest: { [weak self] in self?.service.authorizationRequest() ?? "" },
            activate: { [weak self] key in
                guard let self else { return }
                self.state = try self.service.activate(key: key)
                self.activationMessage = "支付宝沙箱授权已自动生效。"
                self.activationError = nil
            },
            openURL: { NSWorkspace.shared.open($0) }
        )
    }()
    #endif

    #if TEST_PAYMENT
    lazy var testPaymentStore = TestPaymentPurchaseStore(
        machineCode: state.machineCode,
        authorizationRequest: { [weak self] in self?.service.authorizationRequest() ?? "" },
        activate: { [weak self] key in
            guard let self else { return }
            self.state = try self.service.activate(key: key)
            self.activationMessage = "测试授权已自动生效。"
            self.activationError = nil
        },
        openURL: { NSWorkspace.shared.open($0) }
    )
    #endif

    init(service: LicenseService = LicenseService()) {
        self.service = service
        self.state = service.currentState()
        #if ALIPAY_SANDBOX_PAYMENT
        do {
            alipaySandboxPaymentClient = PaymentClient(baseURL: try PaymentServiceConfiguration().baseURL)
        } catch {
            alipaySandboxPaymentClient = nil
            alipaySandboxConfigurationError = error.localizedDescription
        }
        #endif
    }

    var gatewayControlsEnabled: Bool {
        state.allowsGatewayControl
    }

    var machineCode: String { state.machineCode }
    var trialDaysUsed: Int { state.trialDaysUsed }
    var trialDaysRemaining: Int { state.trialDaysRemaining }
    var authorizationRequestCode: String { service.authorizationRequest() }

    var billingGateEnabled: Bool {
        get {
            state.billingGateEnabled
        }
        set {
            service.setBillingGateEnabled(newValue)
            refresh()
        }
    }

    func refresh() {
        state = service.currentState()
    }

    func activate() {
        activationMessage = nil
        activationError = nil

        do {
            state = try service.activate(key: licenseKeyInput)
            licenseKeyInput = ""
            activationMessage = "授权已生效。"
        } catch {
            activationError = error.localizedDescription
        }
    }
}

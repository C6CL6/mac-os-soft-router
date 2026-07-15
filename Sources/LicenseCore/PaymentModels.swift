import Foundation

public enum PaymentOrderStatus: String, Codable, Equatable, Sendable {
    case pending
    case paid
    case licensed
    case failed
    case cancelled
    case expired
}

public struct CreatePaymentOrderRequest: Codable, Equatable, Sendable {
    public let authorizationRequest: String
    public let plan: LicensePlan
    public let appVersion: String
    public let clientRequestID: String

    public init(authorizationRequest: String, plan: LicensePlan, appVersion: String, clientRequestID: String) {
        self.authorizationRequest = authorizationRequest
        self.plan = plan
        self.appVersion = appVersion
        self.clientRequestID = clientRequestID
    }
}

public struct CreatePaymentOrderResponse: Codable, Equatable, Sendable {
    public let orderID: String
    public let checkoutURL: URL
    public let statusToken: String
    public let planName: String
    public let priceText: String
    public let status: PaymentOrderStatus

    public init(
        orderID: String,
        checkoutURL: URL,
        statusToken: String,
        planName: String,
        priceText: String,
        status: PaymentOrderStatus
    ) {
        self.orderID = orderID
        self.checkoutURL = checkoutURL
        self.statusToken = statusToken
        self.planName = planName
        self.priceText = priceText
        self.status = status
    }
}

public struct PaymentOrderStatusResponse: Codable, Equatable, Sendable {
    public let orderID: String
    public let status: PaymentOrderStatus
    public let machineCode: String
    public let plan: LicensePlan
    public let message: String
    public let licenseKey: String?
    public let licenseExpiresAt: Int64?

    public init(
        orderID: String,
        status: PaymentOrderStatus,
        machineCode: String,
        plan: LicensePlan,
        message: String,
        licenseKey: String? = nil,
        licenseExpiresAt: Int64? = nil
    ) {
        self.orderID = orderID
        self.status = status
        self.machineCode = machineCode
        self.plan = plan
        self.message = message
        self.licenseKey = licenseKey
        self.licenseExpiresAt = licenseExpiresAt
    }
}

public struct PaymentOrder: Codable, Equatable, Sendable {
    public let orderID: String
    public let clientRequestID: String
    public let authorizationRequest: String
    public let machineCode: String
    public let plan: LicensePlan
    public let appVersion: String
    public let createdAt: Int64
    public var status: PaymentOrderStatus
    public var licenseKey: String?
    public var licenseExpiresAt: Int64?

    public init(
        orderID: String,
        clientRequestID: String,
        authorizationRequest: String,
        machineCode: String,
        plan: LicensePlan,
        appVersion: String,
        createdAt: Int64,
        status: PaymentOrderStatus = .pending,
        licenseKey: String? = nil,
        licenseExpiresAt: Int64? = nil
    ) {
        self.orderID = orderID
        self.clientRequestID = clientRequestID
        self.authorizationRequest = authorizationRequest
        self.machineCode = machineCode
        self.plan = plan
        self.appVersion = appVersion
        self.createdAt = createdAt
        self.status = status
        self.licenseKey = licenseKey
        self.licenseExpiresAt = licenseExpiresAt
    }
}

import Foundation
import LicenseCore

protocol PaymentClientProtocol: AnyObject {
    func createOrder(_ request: CreatePaymentOrderRequest) async throws -> CreatePaymentOrderResponse
    func fetchStatus(orderID: String, statusToken: String) async throws -> PaymentOrderStatusResponse
}

enum PaymentClientError: LocalizedError {
    case serviceUnavailable
    case insecureCloudURL
    case missingStatusToken
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .serviceUnavailable: return "无法连接云端支付服务，请检查网络、服务地址后重试。"
        case .insecureCloudURL: return "云端支付服务地址必须使用 HTTPS，请检查应用配置后重试。"
        case .missingStatusToken: return "订单状态凭证缺失，无法安全查询付款结果，请重新下单。"
        case .invalidResponse: return "支付服务返回了无法识别的数据，请稍后重试或重新下单。"
        case .server(let message): return message
        }
    }
}

final class PaymentClient: PaymentClientProtocol {
    private let baseURL: URL
    private let session: URLSession
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private static var ordersPath: String {
        #if ALIPAY_SANDBOX_PAYMENT
        "api/v1/vpn-payment/orders"
        #else
        "api/v1/orders"
        #endif
    }

    init(baseURL: URL = URL(string: "http://127.0.0.1:8787")!, session: URLSession? = nil) {
        self.baseURL = baseURL
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 10
            configuration.timeoutIntervalForResource = 10
            self.session = URLSession(configuration: configuration)
        }
    }

    func createOrder(_ request: CreatePaymentOrderRequest) async throws -> CreatePaymentOrderResponse {
        try validateBaseURL()
        var urlRequest = URLRequest(url: baseURL.appending(path: Self.ordersPath))
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try encoder.encode(request)
        return try await send(urlRequest, as: CreatePaymentOrderResponse.self)
    }

    func fetchStatus(orderID: String, statusToken: String) async throws -> PaymentOrderStatusResponse {
        try validateBaseURL()
        guard !statusToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PaymentClientError.missingStatusToken
        }
        var request = URLRequest(url: baseURL.appending(path: "\(Self.ordersPath)/\(orderID)"))
        request.setValue("Bearer \(statusToken)", forHTTPHeaderField: "Authorization")
        return try await send(request, as: PaymentOrderStatusResponse.self)
    }

    private func validateBaseURL() throws {
        guard !isCloudURL(baseURL) || baseURL.scheme?.lowercased() == "https" else {
            throw PaymentClientError.insecureCloudURL
        }
    }

    private func isCloudURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return true }
        return host != "localhost" && host != "127.0.0.1" && host != "::1"
    }

    private func send<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw PaymentClientError.serviceUnavailable
        }
        guard let http = response as? HTTPURLResponse else { throw PaymentClientError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            if let payload = try? decoder.decode([String: String].self, from: data), let message = payload["error"] {
                throw PaymentClientError.server(message)
            }
            throw PaymentClientError.invalidResponse
        }
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw PaymentClientError.invalidResponse
        }
    }
}

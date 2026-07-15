import Foundation
import LicenseCore

protocol PaymentClientProtocol: AnyObject {
    func createOrder(_ request: CreatePaymentOrderRequest) async throws -> CreatePaymentOrderResponse
    func fetchStatus(orderID: String) async throws -> PaymentOrderStatusResponse
}

enum PaymentClientError: LocalizedError {
    case serviceUnavailable
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .serviceUnavailable: return "本地测试支付服务未启动，请先运行服务后重试。"
        case .invalidResponse: return "测试支付服务返回了无法识别的数据。"
        case .server(let message): return message
        }
    }
}

final class PaymentClient: PaymentClientProtocol {
    private let baseURL: URL
    private let session: URLSession
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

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
        var urlRequest = URLRequest(url: baseURL.appending(path: "api/v1/orders"))
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try encoder.encode(request)
        return try await send(urlRequest, as: CreatePaymentOrderResponse.self)
    }

    func fetchStatus(orderID: String) async throws -> PaymentOrderStatusResponse {
        let request = URLRequest(url: baseURL.appending(path: "api/v1/orders/\(orderID)"))
        return try await send(request, as: PaymentOrderStatusResponse.self)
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

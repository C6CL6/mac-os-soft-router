import Foundation
import LicenseCore
import TestPaymentCore

actor RequestRouter {
    private let service: TestPaymentService
    private let encoder = JSONEncoder()

    init(service: TestPaymentService) {
        self.service = service
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    }

    func handle(_ request: HTTPRequest) async -> HTTPResponse {
        do {
            if request.method == "GET", request.path == "/health" {
                return json(status: 200, value: ["status": "ok"])
            }
            if request.method == "POST", request.path == "/api/v1/orders" {
                let input = try JSONDecoder().decode(CreatePaymentOrderRequest.self, from: request.body)
                return json(status: 201, value: try await service.createOrder(input))
            }
            if request.method == "GET", request.path.hasPrefix("/api/v1/orders/") {
                let orderID = String(request.path.dropFirst("/api/v1/orders/".count))
                return json(status: 200, value: try await service.status(orderID: orderID))
            }
            if request.method == "GET", request.path.hasPrefix("/checkout/") {
                let parts = pathComponents(request.path)
                guard parts.count == 2 else { return errorResponse(status: 404, message: "页面不存在。") }
                let status = try await service.status(orderID: parts[1])
                let body = Data(CheckoutRenderer.render(status).utf8)
                return HTTPResponse(statusCode: 200, headers: ["Content-Type": "text/html; charset=utf-8"], body: body)
            }
            if request.method == "POST", request.path.hasPrefix("/checkout/") {
                let parts = pathComponents(request.path)
                guard parts.count == 3 else { return errorResponse(status: 404, message: "页面不存在。") }
                switch parts[2] {
                case "success": _ = try await service.markPaid(orderID: parts[1])
                case "failure": _ = try await service.markFailed(orderID: parts[1])
                case "cancel": _ = try await service.cancel(orderID: parts[1])
                default: return errorResponse(status: 404, message: "操作不存在。")
                }
                return HTTPResponse(statusCode: 303, headers: ["Location": "/checkout/\(parts[1])"])
            }
            if ["GET", "POST"].contains(request.method) {
                return errorResponse(status: 404, message: "接口不存在。")
            }
            return errorResponse(status: 405, message: "请求方法不受支持。")
        } catch is DecodingError {
            return errorResponse(status: 400, message: "请求 JSON 格式不正确。")
        } catch TestPaymentServiceError.unknownOrder {
            return errorResponse(status: 404, message: "找不到该测试订单。")
        } catch {
            return errorResponse(status: 400, message: error.localizedDescription)
        }
    }

    private func json<T: Encodable>(status: Int, value: T) -> HTTPResponse {
        do {
            return HTTPResponse(
                statusCode: status,
                headers: ["Content-Type": "application/json; charset=utf-8"],
                body: try encoder.encode(value)
            )
        } catch {
            return errorResponse(status: 500, message: "响应编码失败。")
        }
    }

    private func errorResponse(status: Int, message: String) -> HTTPResponse {
        json(status: status, value: ["error": message])
    }

    private func pathComponents(_ path: String) -> [String] {
        path.split(separator: "/").map(String.init)
    }
}

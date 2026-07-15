import Foundation
import Darwin

struct HTTPRequest: Equatable {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data

    init(method: String, path: String, headers: [String: String] = [:], body: Data = Data()) {
        self.method = method.uppercased()
        self.path = path
        self.headers = headers
        self.body = body
    }

    init(data: Data) throws {
        guard data.count <= 1_048_576,
              let marker = data.range(of: Data("\r\n\r\n".utf8)),
              let head = String(data: data[..<marker.lowerBound], encoding: .utf8)
        else { throw HTTPServerError.badRequest }
        let lines = head.components(separatedBy: "\r\n")
        let requestLine = lines[0].split(separator: " ")
        guard requestLine.count == 3 else { throw HTTPServerError.badRequest }
        method = String(requestLine[0]).uppercased()
        path = String(requestLine[1]).split(separator: "?", maxSplits: 1).first.map(String.init) ?? "/"
        var parsedHeaders: [String: String] = [:]
        for line in lines.dropFirst() {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { throw HTTPServerError.badRequest }
            parsedHeaders[String(parts[0]).lowercased()] = parts[1].trimmingCharacters(in: .whitespaces)
        }
        headers = parsedHeaders
        let bodyStart = marker.upperBound
        body = Data(data[bodyStart...])
        let expectedLength = Int(parsedHeaders["content-length"] ?? "0") ?? 0
        guard expectedLength == body.count else { throw HTTPServerError.incomplete }
    }
}

struct HTTPResponse: Equatable {
    let statusCode: Int
    var headers: [String: String]
    let body: Data

    init(statusCode: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.statusCode = statusCode
        var merged = headers
        merged["Content-Length"] = String(body.count)
        merged["Connection"] = "close"
        merged["Cache-Control"] = "no-store"
        self.headers = merged
        self.body = body
    }

    func encoded() -> Data {
        let reason: String
        switch statusCode {
        case 200: reason = "OK"
        case 201: reason = "Created"
        case 303: reason = "See Other"
        case 400: reason = "Bad Request"
        case 404: reason = "Not Found"
        case 405: reason = "Method Not Allowed"
        default: reason = "Internal Server Error"
        }
        var text = "HTTP/1.1 \(statusCode) \(reason)\r\n"
        for key in headers.keys.sorted() {
            text += "\(key): \(headers[key]!)\r\n"
        }
        text += "\r\n"
        var data = Data(text.utf8)
        data.append(body)
        return data
    }
}

enum HTTPServerError: Error {
    case badRequest
    case incomplete
    case tooLarge
}

final class HTTPServer: @unchecked Sendable {
    private let router: RequestRouter
    private let queue = DispatchQueue(label: "com.a-tube.test-payment-server")
    private let workers = DispatchQueue(label: "com.a-tube.test-payment-server.workers", attributes: .concurrent)
    private let socketFD: Int32
    private var readSource: DispatchSourceRead?

    init(router: RequestRouter, port: UInt16 = 8787) throws {
        self.router = router
        socketFD = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard socketFD >= 0 else { throw POSIXError(.EIO) }
        var reuse: Int32 = 1
        setsockopt(socketFD, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let bindResult = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(socketFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0, Darwin.listen(socketFD, 16) == 0 else {
            Darwin.close(socketFD)
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    func start() {
        let source = DispatchSource.makeReadSource(fileDescriptor: socketFD, queue: queue)
        source.setEventHandler { [weak self] in
            self?.acceptConnection()
        }
        source.setCancelHandler { [socketFD] in
            Darwin.close(socketFD)
        }
        readSource = source
        source.resume()
        print("测试支付服务已启动：http://127.0.0.1:8787")
    }

    private func acceptConnection() {
        let clientFD = Darwin.accept(socketFD, nil, nil)
        guard clientFD >= 0 else { return }
        workers.async { [weak self] in
            self?.readRequest(from: clientFD)
        }
    }

    private func readRequest(from clientFD: Int32) {
        defer { Darwin.close(clientFD) }
        var accumulated = Data()
        var buffer = [UInt8](repeating: 0, count: 16_384)
        while accumulated.count <= 1_048_576 {
            let count = Darwin.recv(clientFD, &buffer, buffer.count, 0)
            guard count > 0 else { break }
            accumulated.append(contentsOf: buffer.prefix(count))
            do {
                let request = try HTTPRequest(data: accumulated)
                let semaphore = DispatchSemaphore(value: 0)
                Task {
                    let response = await router.handle(request)
                    send(response, to: clientFD)
                    semaphore.signal()
                }
                semaphore.wait()
                return
            } catch HTTPServerError.incomplete {
                continue
            } catch {
                send(HTTPResponse(statusCode: 400), to: clientFD)
                return
            }
        }
        send(HTTPResponse(statusCode: 400), to: clientFD)
    }

    private func send(_ response: HTTPResponse, to clientFD: Int32) {
        let data = response.encoded()
        data.withUnsafeBytes { bytes in
            var sent = 0
            while sent < bytes.count {
                let count = Darwin.send(clientFD, bytes.baseAddress!.advanced(by: sent), bytes.count - sent, 0)
                guard count > 0 else { return }
                sent += count
            }
        }
    }
}

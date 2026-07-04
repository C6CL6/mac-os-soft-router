import Foundation

struct DiagnosticService {
    var commandRunner: CommandRunning = CommandRunner()
    var pingTargets: [String] = ["1.1.1.1", "8.8.8.8"]
    var dnsDomains: [String] = ["apple.com", "youtube.com"]
    var downloadURL: URL = URL(string: "https://speed.cloudflare.com/__down?bytes=5000000")!
    var uploadURL: URL = URL(string: "https://speed.cloudflare.com/__up")!
    var uploadBytes: Int = 1_000_000

    func run(status: GatewayStatus) async -> DiagnosticRun {
        var details: [String] = []
        let latencyResults = pingTargets.map { target in
            let result = runLatency(target: target)
            details.append("== Ping \(target) ==\n\(result.rawOutput)")
            return result
        }

        let dnsResults = dnsDomains.map { domain in
            let result = runDNS(domain: domain)
            details.append("== DNS \(domain) ==\n\(result.rawOutput)")
            return result
        }

        let ipv6Risk = runIPv6Risk()
        details.append("== IPv6 route ==\n\(ipv6Risk.message)")

        let downloadResult = await runDownload()
        details.append("== Download test ==\n\(downloadResult.message)")

        let uploadResult = await runUpload()
        details.append("== Upload test ==\n\(uploadResult.message)")

        return DiagnosticRun(
            status: status,
            latencyResults: latencyResults,
            dnsResults: dnsResults,
            downloadResult: downloadResult,
            uploadResult: uploadResult,
            ipv6Risk: ipv6Risk,
            detailedOutput: details.joined(separator: "\n\n")
        )
    }

    func runLatency(target: String) -> LatencyResult {
        let result = (try? commandRunner.run("/sbin/ping", arguments: ["-c", "5", target])) ?? CommandResult(exitCode: 1, output: "", errorOutput: "ping 执行失败")
        return Self.parsePingOutput(target: target, output: result.combinedOutput, exitCode: result.exitCode)
    }

    func runDNS(domain: String) -> DNSResult {
        let start = Date()
        let result = (try? commandRunner.run("/usr/bin/nslookup", arguments: [domain])) ?? CommandResult(exitCode: 1, output: "", errorOutput: "DNS 执行失败")
        let elapsed = Date().timeIntervalSince(start)
        return Self.parseDNSOutput(domain: domain, output: result.combinedOutput, exitCode: result.exitCode, elapsedSeconds: elapsed)
    }

    func runIPv6Risk() -> IPv6RiskResult {
        let result = (try? commandRunner.run("/usr/sbin/netstat", arguments: ["-rn", "-f", "inet6"])) ?? CommandResult(exitCode: 1, output: "", errorOutput: "IPv6 路由检查失败")
        return Self.parseIPv6DefaultRoute(output: result.combinedOutput, exitCode: result.exitCode)
    }

    func runDownload() async -> DownloadSpeedResult {
        await downloadSpeed(url: downloadURL)
    }

    func runUpload() async -> UploadSpeedResult {
        await uploadSpeed(url: uploadURL, bytes: uploadBytes)
    }

    static func parsePingOutput(target: String, output: String, exitCode: Int32) -> LatencyResult {
        let loss = firstMatch(in: output, pattern: #"([0-9]+(?:\.[0-9]+)?)% packet loss"#).flatMap(Double.init)
        var average: Double?
        if let summary = output.components(separatedBy: .newlines).first(where: { $0.contains("min/avg/max") || $0.contains("round-trip") }) {
            let tail = summary.components(separatedBy: "=").last?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let parts = tail.components(separatedBy: "/")
            if parts.count >= 2 {
                average = Double(parts[1])
            }
        }

        let status: DiagnosticStatus
        if exitCode != 0 || average == nil || loss == 100 {
            status = .failed
        } else if (loss ?? 0) > 0 || (average ?? 0) > 200 {
            status = .warning
        } else {
            status = .ok
        }

        return LatencyResult(target: target, averageLatencyMs: average, packetLossPercent: loss, status: status, rawOutput: output)
    }

    static func parseDNSOutput(domain: String, output: String, exitCode: Int32, elapsedSeconds: TimeInterval) -> DNSResult {
        let lines = output.components(separatedBy: .newlines)
        let address = lines
            .compactMap { line -> String? in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard trimmed.hasPrefix("Address:") else { return nil }
                let value = trimmed.replacingOccurrences(of: "Address:", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.contains("#"), GatewayService.isValidIPv4(value) else { return nil }
                return value
            }
            .first
        let status: DiagnosticStatus = exitCode == 0 && address != nil ? .ok : .failed
        return DNSResult(domain: domain, resolvedAddress: address, elapsedMs: elapsedSeconds * 1000, status: status, rawOutput: output)
    }

    static func parseIPv6DefaultRoute(output: String, exitCode: Int32) -> IPv6RiskResult {
        guard exitCode == 0 else {
            return IPv6RiskResult(hasDefaultRoute: false, status: .unknown, message: "无法检查 IPv6 默认路由。")
        }

        let defaultInterfaces = output.components(separatedBy: .newlines).compactMap { line -> String? in
            let parts = line.split { $0 == " " || $0 == "\t" }.map(String.init)
            guard parts.first == "default" else {
                return nil
            }
            return parts.last
        }

        guard !defaultInterfaces.isEmpty else {
            return IPv6RiskResult(hasDefaultRoute: false, status: .ok, message: "未检测到 IPv6 默认路由。")
        }

        let riskyInterfaces = defaultInterfaces.filter { interface in
            !interface.hasPrefix("utun") && interface != "lo0" && !interface.hasPrefix("awdl") && !interface.hasPrefix("llw")
        }

        if riskyInterfaces.isEmpty {
            return IPv6RiskResult(hasDefaultRoute: true, status: .ok, message: "仅检测到 VPN 隧道上的 IPv6 默认路由，通常不是家庭路由器 IPv6 绕路。")
        }

        return IPv6RiskResult(
            hasDefaultRoute: true,
            status: .warning,
            message: "检测到 \(riskyInterfaces.joined(separator: ", ")) 上的 IPv6 默认路由，可能存在绕过 IPv4 软路由的潜在风险。"
        )
    }

    private func downloadSpeed(url: URL) async -> DownloadSpeedResult {
        let start = Date()
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            let (data, response) = try await URLSession.shared.data(for: request)
            let elapsed = max(Date().timeIntervalSince(start), 0.001)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return DownloadSpeedResult(url: url, bytes: 0, elapsedSeconds: elapsed, status: .failed, message: "测速目标返回 HTTP \(http.statusCode)。")
            }
            return DownloadSpeedResult(url: url, bytes: data.count, elapsedSeconds: elapsed, status: data.isEmpty ? .failed : .ok, message: "下载 \(data.count) 字节，用时 \(String(format: "%.2f", elapsed)) 秒。")
        } catch {
            return DownloadSpeedResult(url: url, bytes: 0, elapsedSeconds: max(Date().timeIntervalSince(start), 0.001), status: .failed, message: "测速目标不可用：\(error.localizedDescription)")
        }
    }

    private func uploadSpeed(url: URL, bytes: Int) async -> UploadSpeedResult {
        let payload = Data(repeating: 0x61, count: bytes)
        let start = Date()
        do {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 12
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            let (_, response) = try await URLSession.shared.upload(for: request, from: payload)
            let elapsed = max(Date().timeIntervalSince(start), 0.001)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return UploadSpeedResult(url: url, bytes: 0, elapsedSeconds: elapsed, status: .failed, message: "上传测速目标返回 HTTP \(http.statusCode)。")
            }
            return UploadSpeedResult(url: url, bytes: payload.count, elapsedSeconds: elapsed, status: .ok, message: "上传 \(payload.count) 字节，用时 \(String(format: "%.2f", elapsed)) 秒。")
        } catch {
            return UploadSpeedResult(url: url, bytes: 0, elapsedSeconds: max(Date().timeIntervalSince(start), 0.001), status: .failed, message: "上传测速目标不可用：\(error.localizedDescription)")
        }
    }

    private static func firstMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1, let valueRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[valueRange])
    }
}

import Foundation

enum DiagnosticStatus: String, Equatable {
    case ok
    case warning
    case failed
    case unknown

    var title: String {
        switch self {
        case .ok:
            return "正常"
        case .warning:
            return "需要处理"
        case .failed:
            return "需要处理"
        case .unknown:
            return "无法检测"
        }
    }
}

enum DiagnosticUpdate: Equatable {
    case latency(LatencyResult)
    case dns(DNSResult)
    case download(DownloadSpeedResult)
    case upload(UploadSpeedResult)
    case ipv6(IPv6RiskResult)
}

struct LatencyResult: Equatable, Identifiable {
    var id: String { target }
    let target: String
    let averageLatencyMs: Double?
    let packetLossPercent: Double?
    let status: DiagnosticStatus
    let rawOutput: String

    var latencyText: String {
        guard let averageLatencyMs else { return "未返回" }
        return String(format: "%.1f ms", averageLatencyMs)
    }

    var packetLossText: String {
        guard let packetLossPercent else { return "未返回" }
        return String(format: "%.0f%%", packetLossPercent)
    }

    var displayStatus: DiagnosticStatus {
        status == .failed ? .unknown : status
    }

    var diagnosticMessage: String {
        if averageLatencyMs == nil || packetLossPercent == 100 || status == .failed {
            return "ping 未返回；如果 DNS、下载和上传正常，可忽略。"
        }
        return "丢包 \(packetLossText)"
    }
}

struct DNSResult: Equatable, Identifiable {
    var id: String { domain }
    let domain: String
    let resolvedAddress: String?
    let elapsedMs: Double
    let status: DiagnosticStatus
    let rawOutput: String

    var elapsedText: String {
        String(format: "%.0f ms", elapsedMs)
    }
}

struct DownloadSpeedResult: Equatable {
    let url: URL
    let bytes: Int
    let elapsedSeconds: TimeInterval
    let status: DiagnosticStatus
    let message: String

    var mbps: Double {
        guard elapsedSeconds > 0 else { return 0 }
        return Double(bytes) * 8 / elapsedSeconds / 1_000_000
    }

    var speedText: String {
        status == .ok ? String(format: "%.1f Mbps", mbps) : "无法测速"
    }
}

struct UploadSpeedResult: Equatable {
    let url: URL
    let bytes: Int
    let elapsedSeconds: TimeInterval
    let status: DiagnosticStatus
    let message: String

    var mbps: Double {
        guard elapsedSeconds > 0 else { return 0 }
        return Double(bytes) * 8 / elapsedSeconds / 1_000_000
    }

    var speedText: String {
        status == .ok ? String(format: "%.1f Mbps", mbps) : "无法测速"
    }
}

struct IPv6RiskResult: Equatable {
    let hasDefaultRoute: Bool
    let status: DiagnosticStatus
    let message: String
}

struct DiagnosticRun: Equatable {
    let timestamp: Date
    let status: GatewayStatus
    let latencyResults: [LatencyResult]
    let dnsResults: [DNSResult]
    let downloadResult: DownloadSpeedResult?
    let uploadResult: UploadSpeedResult?
    let ipv6Risk: IPv6RiskResult
    let detailedOutput: String

    init(
        timestamp: Date = Date(),
        status: GatewayStatus,
        latencyResults: [LatencyResult],
        dnsResults: [DNSResult],
        downloadResult: DownloadSpeedResult?,
        uploadResult: UploadSpeedResult? = nil,
        ipv6Risk: IPv6RiskResult,
        detailedOutput: String
    ) {
        self.timestamp = timestamp
        self.status = status
        self.latencyResults = latencyResults
        self.dnsResults = dnsResults
        self.downloadResult = downloadResult
        self.uploadResult = uploadResult
        self.ipv6Risk = ipv6Risk
        self.detailedOutput = detailedOutput
    }

    var overallStatus: DiagnosticStatus {
        if status.health == .inactive {
            return .failed
        }

        let coreChecks = dnsResults.map(\.status) + [downloadResult?.status ?? .unknown, uploadResult?.status ?? .unknown]
        if coreChecks.contains(.failed) || ipv6Risk.status == .warning {
            return .failed
        }
        if status.health == .partial || coreChecks.contains(.warning) {
            return .failed
        }
        if coreChecks.contains(.unknown) {
            return .warning
        }
        return .ok
    }

    var summaryTitle: String {
        switch overallStatus {
        case .ok:
            return "网络可用"
        case .warning:
            return "无法检测"
        case .failed:
            return "需要处理"
        case .unknown:
            return "尚未检测"
        }
    }

    var summaryMessage: String {
        switch overallStatus {
        case .ok:
            if latencyResults.contains(where: { $0.status != .ok }) {
                return "DNS、下载和上传测试正常。延迟测试未返回时，通常是 VPN 或目标服务器屏蔽 ping，不影响正常访问。"
            }
            return "VPN、转发、DNS、下载和上传测速基本可用。"
        case .warning:
            return "部分检测没有返回结果。请重新检测；如果反复出现，再检查 VPN 和网络连接。"
        case .failed:
            return "发现需要处理的问题。请按异常卡片里的说明调整后重新检测。"
        case .unknown:
            return "尚未完成诊断。"
        }
    }
    func replacing(
        timestamp: Date = Date(),
        latencyResults: [LatencyResult]? = nil,
        dnsResults: [DNSResult]? = nil,
        downloadResult: DownloadSpeedResult? = nil,
        uploadResult: UploadSpeedResult? = nil,
        ipv6Risk: IPv6RiskResult? = nil,
        detail: String
    ) -> DiagnosticRun {
        let updatedDetails = detailedOutput.isEmpty ? detail : detailedOutput + "\n\n" + detail
        return DiagnosticRun(
            timestamp: timestamp,
            status: status,
            latencyResults: latencyResults ?? self.latencyResults,
            dnsResults: dnsResults ?? self.dnsResults,
            downloadResult: downloadResult ?? self.downloadResult,
            uploadResult: uploadResult ?? self.uploadResult,
            ipv6Risk: ipv6Risk ?? self.ipv6Risk,
            detailedOutput: updatedDetails
        )
    }

}

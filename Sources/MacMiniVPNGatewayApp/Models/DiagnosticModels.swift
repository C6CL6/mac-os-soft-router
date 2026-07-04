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
            return "需关注"
        case .failed:
            return "无法判断"
        case .unknown:
            return "未检测"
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
        guard let averageLatencyMs else { return "未知" }
        return String(format: "%.1f ms", averageLatencyMs)
    }

    var packetLossText: String {
        guard let packetLossPercent else { return "未知" }
        return String(format: "%.0f%%", packetLossPercent)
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
        let checks = latencyResults.map(\.status) + dnsResults.map(\.status) + [downloadResult?.status ?? .unknown, uploadResult?.status ?? .unknown]
        if checks.contains(.failed) {
            return .failed
        }
        if status.health == .partial || checks.contains(.warning) || checks.contains(.unknown) {
            return .warning
        }
        return .ok
    }

    var summaryTitle: String {
        switch overallStatus {
        case .ok:
            return "状态正常"
        case .warning:
            return "可用但需关注"
        case .failed:
            return "无法完成诊断"
        case .unknown:
            return "尚未检测"
        }
    }

    var summaryMessage: String {
        switch overallStatus {
        case .ok:
            return "VPN、转发、DNS、延迟、下载和上传测速基本可用。"
        case .warning:
            return "核心链路可用，但有检查项需要关注，请查看下方结果。"
        case .failed:
            return "无法完整判断网络质量，可能存在关键链路异常或测速目标不可用。"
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

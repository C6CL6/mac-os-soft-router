import Foundation

enum GatewayScript: String, CaseIterable {
    case status = "status.sh"
    case start = "start.sh"
    case stop = "stop.sh"
    case installLaunchd = "install-launchd.sh"
    case uninstallLaunchd = "uninstall-launchd.sh"

    var displayName: String {
        switch self {
        case .status:
            return "状态"
        case .start:
            return "启动网关"
        case .stop:
            return "停止网关"
        case .installLaunchd:
            return "安装开机自启"
        case .uninstallLaunchd:
            return "卸载开机自启"
        }
    }
}

struct CommandResult: Equatable {
    let exitCode: Int32
    let output: String
    let errorOutput: String

    var succeeded: Bool {
        exitCode == 0
    }

    var combinedOutput: String {
        [output, errorOutput]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}

struct GatewayStatus: Equatable {
    var rawOutput: String
    var lanInterface: String?
    var lanIP: String?
    var lanCIDR: String?
    var pfAnchor: String?
    var vpnInterface: String?
    var ipv4Forwarding: String?
    var recentLog: String?

    var health: GatewayHealth {
        let hasLAN = lanInterface?.isEmpty == false && lanIP?.isEmpty == false
        let hasVPN = vpnInterface?.hasPrefix("utun") == true
        let forwardingEnabled = ipv4Forwarding == "1"

        if hasLAN && hasVPN && forwardingEnabled {
            return .active
        }

        if hasLAN || hasVPN || forwardingEnabled {
            return .partial
        }

        return .inactive
    }

    static let empty = GatewayStatus(rawOutput: "")

    init(rawOutput: String) {
        self.rawOutput = rawOutput
        self.lanInterface = Self.value(after: "LAN interface:", in: rawOutput)
        self.lanIP = Self.value(after: "LAN IP:", in: rawOutput)
        self.lanCIDR = Self.value(after: "LAN CIDR:", in: rawOutput)
        self.pfAnchor = Self.value(after: "PF anchor:", in: rawOutput)
        self.vpnInterface = Self.routeValue(after: "interface:", in: rawOutput)
        self.ipv4Forwarding = Self.value(after: "net.inet.ip.forwarding:", in: rawOutput)
        self.recentLog = Self.section(named: "== Recent log ==", in: rawOutput)
    }

    private static func value(after marker: String, in text: String) -> String? {
        text
            .components(separatedBy: .newlines)
            .compactMap { line -> String? in
                guard let range = line.range(of: marker) else {
                    return nil
                }
                let value = line[range.upperBound...]
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return value.isEmpty ? nil : value
            }
            .first
    }

    private static func section(named marker: String, in text: String) -> String? {
        guard let range = text.range(of: marker) else {
            return nil
        }
        let tail = text[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        return tail.isEmpty ? nil : String(tail)
    }

    private static func routeValue(after marker: String, in text: String) -> String? {
        guard let routeHeader = text.range(of: "== VPN route") else {
            return nil
        }

        let routeAndFollowing = text[routeHeader.lowerBound...]
        let routeSectionEnd = routeAndFollowing
            .range(of: "\n==", options: [], range: routeAndFollowing.index(after: routeAndFollowing.startIndex)..<routeAndFollowing.endIndex)?
            .lowerBound ?? routeAndFollowing.endIndex
        let routeSection = String(routeAndFollowing[..<routeSectionEnd])
        return value(after: marker, in: routeSection)
    }
}

enum GatewayHealth: Equatable {
    case active
    case partial
    case inactive

    var localizedTitle: String {
        switch self {
        case .active:
            return "运行中"
        case .partial:
            return "部分就绪"
        case .inactive:
            return "未运行"
        }
    }

    var localizedSummary: String {
        switch self {
        case .active:
            return "VPN 出口、内网地址与 IPv4 转发均已就绪"
        case .partial:
            return "部分检查通过，建议刷新状态或检查 VPN"
        case .inactive:
            return "未检测到可用的网关状态"
        }
    }
}

struct GatewayDevice: Identifiable, Equatable {
    let id: String
    let ipAddress: String
    let macAddress: String?
    let firstSeen: Date
    let lastSeen: Date

    var durationText: String {
        let seconds = max(0, Int(lastSeen.timeIntervalSince(firstSeen)))
        if seconds < 60 {
            return "少于 1 分钟"
        }
        let minutes = seconds / 60
        if minutes < 60 {
            return "约 \(minutes) 分钟"
        }
        let hours = minutes / 60
        return "约 \(hours) 小时"
    }
}

struct TrafficSnapshot: Equatable {
    var inboundBytes: Int64
    var outboundBytes: Int64

    static let empty = TrafficSnapshot(inboundBytes: 0, outboundBytes: 0)

    func subtracting(_ baseline: TrafficSnapshot) -> TrafficSnapshot {
        TrafficSnapshot(
            inboundBytes: max(0, inboundBytes - baseline.inboundBytes),
            outboundBytes: max(0, outboundBytes - baseline.outboundBytes)
        )
    }

    var inboundText: String {
        Self.format(bytes: inboundBytes)
    }

    var outboundText: String {
        Self.format(bytes: outboundBytes)
    }

    private static func format(bytes: Int64) -> String {
        if bytes <= 0 {
            return "暂无数据"
        }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var index = 0
        while value >= 1024 && index < units.count - 1 {
            value /= 1024
            index += 1
        }
        return String(format: "%.1f %@", value, units[index])
    }
}

enum GatewayValidationError: LocalizedError, Equatable {
    case missingGatewayDirectory(String)
    case missingScript(String)
    case invalidIPAddress(String)

    var errorDescription: String? {
        switch self {
        case .missingGatewayDirectory(let path):
            return "找不到网关运行目录：\(path)"
        case .missingScript(let path):
            return "找不到网关脚本：\(path)"
        case .invalidIPAddress(let ipAddress):
            return "无效的 IP 地址：\(ipAddress)"
        }
    }
}

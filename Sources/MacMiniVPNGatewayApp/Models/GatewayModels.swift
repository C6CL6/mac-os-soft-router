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
            return "Status"
        case .start:
            return "Start Gateway"
        case .stop:
            return "Stop Gateway"
        case .installLaunchd:
            return "Install Auto Start"
        case .uninstallLaunchd:
            return "Uninstall Auto Start"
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

enum GatewayValidationError: LocalizedError, Equatable {
    case missingGatewayDirectory(String)
    case missingScript(String)

    var errorDescription: String? {
        switch self {
        case .missingGatewayDirectory(let path):
            return "Gateway directory does not exist: \(path)"
        case .missingScript(let path):
            return "Gateway script does not exist: \(path)"
        }
    }
}

import Foundation

enum TopologyLinkStatus: String, Equatable {
    case active
    case unconfirmed
    case inactive
    case blocked

    var title: String {
        switch self {
        case .active:
            return "Active"
        case .unconfirmed:
            return "未确认"
        case .inactive:
            return "Inactive"
        case .blocked:
            return "Blocked"
        }
    }
}

enum TopologyDevicePresentation {
    static func displayName(for device: GatewayDevice, note: String) -> String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? device.ipAddress : trimmed
    }

    static func linkStatus(isRouted: Bool, isBlocked: Bool) -> TopologyLinkStatus {
        if isBlocked {
            return .blocked
        }
        return isRouted ? .active : .unconfirmed
    }
}

struct TopologyGatewayLinks: Equatable {
    let vpn: TopologyLinkStatus
    let forwarding: TopologyLinkStatus
    let internet: TopologyLinkStatus

    init(status: GatewayStatus) {
        let vpnActive = status.vpnInterface?.hasPrefix("utun") == true
        let forwardingActive = status.ipv4Forwarding == "1" && status.health == .active
        vpn = vpnActive ? .active : .inactive
        forwarding = forwardingActive ? .active : .inactive
        internet = vpnActive && forwardingActive ? .active : .inactive
    }
}

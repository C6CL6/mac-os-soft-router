import Foundation


enum TopologyOrientation: String, CaseIterable, Identifiable, Equatable {
    case horizontal
    case vertical

    static let storageKey = "topology.orientation"
    static let defaultValue: TopologyOrientation = .horizontal
    static let defaultRawValue = TopologyOrientation.defaultValue.rawValue

    var id: String { rawValue }

    var title: String {
        switch self {
        case .horizontal:
            return "横图"
        case .vertical:
            return "竖图"
        }
    }

    static func load(from defaults: UserDefaults = .standard) -> TopologyOrientation {
        guard let rawValue = defaults.string(forKey: storageKey), let orientation = TopologyOrientation(rawValue: rawValue) else {
            return defaultValue
        }
        return orientation
    }
}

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

enum TopologyHopKind: Equatable {
    case homeGateway
    case macMiniLAN
    case nat
    case vpnTunnel
    case vpnExit
    case internet
}

struct TopologyHop: Equatable, Identifiable {
    let kind: TopologyHopKind
    let title: String
    let subtitle: String
    let status: TopologyLinkStatus

    var id: String {
        title
    }
}

struct TopologyPathLink: Equatable, Identifiable {
    let from: TopologyHopKind
    let to: TopologyHopKind
    let label: String
    let status: TopologyLinkStatus

    var id: String {
        "\(from)-\(to)"
    }
}

struct TopologyPath: Equatable {
    let hops: [TopologyHop]
    let links: [TopologyPathLink]

    init(status: GatewayStatus, homeGatewayIP: String?) {
        let gatewayLinks = TopologyGatewayLinks(status: status)
        let lanActive: TopologyLinkStatus = (status.lanInterface?.isEmpty == false && status.lanIP?.isEmpty == false) ? .active : .inactive
        let homeStatus: TopologyLinkStatus = homeGatewayIP?.isEmpty == false ? .active : .unconfirmed
        let homeSubtitle = homeGatewayIP ?? "未确认"
        let lanSubtitle = [status.lanInterface, status.lanIP].compactMap { $0 }.joined(separator: " / ")
        let vpnSubtitle = status.vpnInterface?.hasPrefix("utun") == true ? status.vpnInterface! : "未检测到"

        hops = [
            TopologyHop(kind: .homeGateway, title: "家庭路由/AP/交换机", subtitle: homeSubtitle, status: homeStatus),
            TopologyHop(kind: .macMiniLAN, title: "Mac mini 内网口", subtitle: lanSubtitle.isEmpty ? "未检测到" : lanSubtitle, status: lanActive),
            TopologyHop(kind: .nat, title: "pf/NAT 转发", subtitle: status.ipv4Forwarding == "1" ? "IPv4 转发已开启" : "IPv4 转发未开启", status: gatewayLinks.forwarding),
            TopologyHop(kind: .vpnTunnel, title: "VPN 隧道", subtitle: vpnSubtitle, status: gatewayLinks.vpn),
            TopologyHop(kind: .vpnExit, title: "VPN 出口", subtitle: vpnSubtitle, status: gatewayLinks.vpn),
            TopologyHop(kind: .internet, title: "互联网", subtitle: gatewayLinks.internet.title, status: gatewayLinks.internet)
        ]

        links = [
            TopologyPathLink(from: .homeGateway, to: .macMiniLAN, label: "内网二层/三层", status: lanActive),
            TopologyPathLink(from: .macMiniLAN, to: .nat, label: "pf/NAT", status: gatewayLinks.forwarding),
            TopologyPathLink(from: .nat, to: .vpnTunnel, label: "转入 VPN", status: gatewayLinks.vpn),
            TopologyPathLink(from: .vpnTunnel, to: .vpnExit, label: "隧道出口", status: gatewayLinks.vpn),
            TopologyPathLink(from: .vpnExit, to: .internet, label: "访问互联网", status: gatewayLinks.internet)
        ]
    }
}

import SwiftUI

struct TopologyView: View {
    @ObservedObject var store: GatewayStore

    private var topologyPath: TopologyPath {
        TopologyPath(status: store.status, homeGatewayIP: store.homeGatewayIP)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            topologyHeader
            hopByHopDiagram
            deviceLegend
        }
    }

    private var topologyHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            statusPill(title: store.status.health.localizedTitle, status: store.status.health == .active ? .active : .inactive)
            statusPill(title: "经过网关 \(store.routedDevices.count)/\(store.devices.count)", status: store.routedDevices.isEmpty ? .unconfirmed : .active)
            statusPill(title: "VPN \(store.status.vpnInterface ?? "未检测到")", status: topologyPath.hops.first(where: { $0.kind == .vpnTunnel })?.status ?? .inactive)
            statusPill(title: "家庭网关 \(store.homeGatewayIP ?? "未确认")", status: store.homeGatewayIP == nil ? .unconfirmed : .active)
            Spacer()
            Button {
                store.refreshStatus()
            } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            .disabled(store.isBusy)
        }
        .padding(14)
        .background(DashboardPalette.surface.opacity(0.82))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(DashboardPalette.line.opacity(0.32), lineWidth: 1)
        )
    }

    private var hopByHopDiagram: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .center, spacing: 12) {
                deviceColumn

                hopLink(status: aggregateDeviceStatus, label: "设备接入")
                    .frame(width: 130)

                ForEach(Array(topologyPath.hops.enumerated()), id: \.element.id) { index, hop in
                    hopNode(hop)
                    if index < topologyPath.links.count {
                        hopLink(status: topologyPath.links[index].status, label: topologyPath.links[index].label)
                            .frame(width: 135)
                    }
                }
            }
            .padding(18)
            .frame(minHeight: 350, alignment: .center)
        }
        .background(dashboardCardBackground(strength: 0.78))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(DashboardPalette.line.opacity(0.35), lineWidth: 1)
        )
    }

    private var deviceColumn: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("内网设备")
                .font(.headline)
                .foregroundStyle(DashboardPalette.text)

            if store.devices.isEmpty {
                emptyDeviceNode
            } else {
                ForEach(store.devices) { device in
                    deviceNode(device)
                }
            }
        }
        .frame(width: 260, alignment: .leading)
    }

    private var emptyDeviceNode: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("暂无设备", systemImage: "desktopcomputer.trianglebadge.exclamationmark")
                .font(.headline)
            Text("刷新后显示 ARP / pf state 中识别到的设备")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DashboardPalette.surface.opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func deviceNode(_ device: GatewayDevice) -> some View {
        let status = TopologyDevicePresentation.linkStatus(isRouted: store.isRouted(device), isBlocked: store.isBlocked(device))
        return HStack(spacing: 10) {
            Image(systemName: store.isRouted(device) ? "network" : "display")
                .foregroundStyle(color(for: status))
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(TopologyDevicePresentation.displayName(for: device, note: store.deviceNote(for: device)))
                    .font(.headline)
                    .lineLimit(1)
                Text(device.macAddress.map { "\(device.ipAddress) / \($0)" } ?? "\(device.ipAddress) / MAC 未知")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            statusBadge(status)
        }
        .padding(10)
        .background(DashboardPalette.surface.opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(color(for: status).opacity(0.38), lineWidth: 1)
        )
    }

    private func hopNode(_ hop: TopologyHop) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon(for: hop.kind))
                .font(.title2)
                .foregroundStyle(color(for: hop.status))
            Text(hop.title)
                .font(.headline)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            Text(hop.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            statusBadge(hop.status)
        }
        .padding(14)
        .frame(width: 175, height: 145)
        .background(DashboardPalette.surface.opacity(0.9))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(color(for: hop.status).opacity(0.42), lineWidth: 1)
        )
    }

    private func hopLink(status: TopologyLinkStatus, label: String) -> some View {
        VStack(spacing: 7) {
            TimelineView(.animation) { timeline in
                GeometryReader { proxy in
                    let width = proxy.size.width
                    let phase = CGFloat(timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6)
                    ZStack(alignment: .leading) {
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: proxy.size.height / 2))
                            path.addLine(to: CGPoint(x: width, y: proxy.size.height / 2))
                        }
                        .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: status == .unconfirmed || status == .inactive ? [6, 5] : []))
                        .foregroundStyle(color(for: status).opacity(status == .inactive ? 0.42 : 0.9))

                        if shouldAnimate(status) {
                            Circle()
                                .fill(color(for: status))
                                .frame(width: 8, height: 8)
                                .offset(x: max(0, width - 8) * phase, y: proxy.size.height / 2 - 4)
                        }

                        if status == .blocked {
                            Image(systemName: "nosign")
                                .foregroundStyle(color(for: status))
                                .offset(x: max(0, width / 2 - 8), y: proxy.size.height / 2 - 8)
                        } else {
                            Image(systemName: "arrow.right")
                                .font(.caption)
                                .foregroundStyle(color(for: status))
                                .offset(x: max(0, width - 18), y: proxy.size.height / 2 - 8)
                        }
                    }
                }
            }
            .frame(height: 20)

            Text(label)
                .font(.caption2)
                .foregroundStyle(DashboardPalette.mutedText)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            statusBadge(status)
        }
    }

    private var deviceLegend: some View {
        HStack(spacing: 10) {
            statusPill(title: "Active：正在走软路由或链路可用", status: .active)
            statusPill(title: "未确认：可见但未确认经过 VPN", status: .unconfirmed)
            statusPill(title: "Inactive：链路未就绪", status: .inactive)
            statusPill(title: "Blocked：已阻止", status: .blocked)
        }
        .padding(.top, 2)
    }

    private func shouldAnimate(_ status: TopologyLinkStatus) -> Bool {
        status == .active && (store.trafficSnapshot.inboundBytes > 0 || store.trafficSnapshot.outboundBytes > 0)
    }

    private var aggregateDeviceStatus: TopologyLinkStatus {
        if store.devices.contains(where: { store.isBlocked($0) }) {
            return .blocked
        }
        if store.devices.contains(where: { store.isRouted($0) }) {
            return .active
        }
        return store.devices.isEmpty ? .inactive : .unconfirmed
    }

    private func statusPill(title: String, status: TopologyLinkStatus) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color(for: status))
                .frame(width: 7, height: 7)
            Text(title)
                .font(.caption)
                .fontWeight(.semibold)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(color(for: status).opacity(0.12))
        .clipShape(Capsule())
    }

    private func statusBadge(_ status: TopologyLinkStatus) -> some View {
        Text(status.title)
            .font(.caption2)
            .fontWeight(.bold)
            .foregroundStyle(color(for: status))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color(for: status).opacity(0.12))
            .clipShape(Capsule())
    }

    private func icon(for kind: TopologyHopKind) -> String {
        switch kind {
        case .homeGateway:
            return "wifi.router"
        case .macMiniLAN:
            return "macmini"
        case .nat:
            return "firewall"
        case .vpnTunnel:
            return "point.topleft.down.to.point.bottomright.curvepath"
        case .vpnExit:
            return "lock.shield"
        case .internet:
            return "globe"
        }
    }

    private func color(for status: TopologyLinkStatus) -> Color {
        switch status {
        case .active:
            return DashboardPalette.green
        case .unconfirmed:
            return DashboardPalette.line
        case .inactive:
            return DashboardPalette.mutedText
        case .blocked:
            return DashboardPalette.brick
        }
    }

    private func dashboardCardBackground(strength: Double) -> some ShapeStyle {
        LinearGradient(
            colors: [
                DashboardPalette.surface.opacity(strength),
                DashboardPalette.paper.opacity(strength * 0.94)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

import SwiftUI

struct TopologyView: View {
    @ObservedObject var store: GatewayStore

    private var gatewayLinks: TopologyGatewayLinks {
        TopologyGatewayLinks(status: store.status)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            topologyHeader
            if store.devices.isEmpty {
                emptyTopology
            } else {
                topologyDiagram
            }
        }
    }

    private var topologyHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            statusPill(title: store.status.health.localizedTitle, status: store.status.health == .active ? .active : .inactive)
            statusPill(title: "经过网关 \(store.routedDevices.count)/\(store.devices.count)", status: store.routedDevices.isEmpty ? .unconfirmed : .active)
            statusPill(title: "VPN \(store.status.vpnInterface ?? "未检测到")", status: gatewayLinks.vpn)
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

    private var topologyDiagram: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                topologyColumnTitle("内网设备")
                ForEach(store.devices) { device in
                    deviceNode(device)
                }
            }
            .frame(minWidth: 230, maxWidth: 300, alignment: .leading)

            VStack(spacing: 10) {
                ForEach(store.devices) { device in
                    flowLink(status: TopologyDevicePresentation.linkStatus(isRouted: store.isRouted(device), isBlocked: store.isBlocked(device)), label: deviceLinkLabel(device))
                }
            }
            .frame(width: 160)

            VStack(spacing: 12) {
                topologyNode(
                    title: "Mac OS软路由",
                    subtitle: store.status.health.localizedTitle,
                    systemImage: "router",
                    status: store.status.health == .active ? .active : .inactive
                )

                flowLink(status: gatewayLinks.forwarding, label: "转发 / NAT")
                    .frame(width: 150)

                topologyNode(
                    title: "VPN 出口",
                    subtitle: store.status.vpnInterface ?? "未检测到",
                    systemImage: "lock.shield",
                    status: gatewayLinks.vpn
                )

                flowLink(status: gatewayLinks.internet, label: "VPN 出口 -> 互联网")
                    .frame(width: 170)

                topologyNode(
                    title: "互联网",
                    subtitle: gatewayLinks.internet.title,
                    systemImage: "globe",
                    status: gatewayLinks.internet
                )
            }
            .frame(minWidth: 210)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(dashboardCardBackground(strength: 0.78))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(DashboardPalette.line.opacity(0.35), lineWidth: 1)
        )
    }

    private var emptyTopology: some View {
        VStack(spacing: 10) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
                .font(.largeTitle)
                .foregroundStyle(DashboardPalette.mutedText)
            Text("暂无可显示设备")
                .font(.headline)
            Text("刷新状态后，拓扑图会显示当前识别到的内网设备和链路状态。")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(DashboardPalette.surface.opacity(0.78))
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

    private func topologyNode(title: String, subtitle: String, systemImage: String, status: TopologyLinkStatus) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(color(for: status))
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            statusBadge(status)
        }
        .padding(14)
        .frame(width: 190)
        .background(DashboardPalette.surface.opacity(0.9))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(color(for: status).opacity(0.42), lineWidth: 1)
        )
    }

    private func flowLink(status: TopologyLinkStatus, label: String) -> some View {
        VStack(spacing: 5) {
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

                        if status == .active {
                            Circle()
                                .fill(color(for: status))
                                .frame(width: 8, height: 8)
                                .offset(x: max(0, width - 8) * phase, y: proxy.size.height / 2 - 4)
                        }

                        Image(systemName: "arrow.right")
                            .font(.caption)
                            .foregroundStyle(color(for: status))
                            .offset(x: max(0, width - 18), y: proxy.size.height / 2 - 8)
                    }
                }
            }
            .frame(height: 18)

            HStack(spacing: 6) {
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(DashboardPalette.mutedText)
                    .lineLimit(1)
                statusBadge(status)
            }
        }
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

    private func topologyColumnTitle(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(DashboardPalette.text)
    }

    private func deviceLinkLabel(_ device: GatewayDevice) -> String {
        if store.isBlocked(device) {
            return "设备 -> 软路由"
        }
        return store.isRouted(device) ? "设备 -> 软路由" : "内网可见"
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

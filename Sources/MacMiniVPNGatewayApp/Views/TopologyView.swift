import AppKit
import SwiftUI

struct TopologyView: View {
    @ObservedObject var store: GatewayStore
    @AppStorage(TopologyOrientation.storageKey) private var orientationRawValue = TopologyOrientation.defaultRawValue
    @State private var isShowingUnconfirmedDevices = false

    private var topologyPath: TopologyPath {
        TopologyPath(status: store.status, homeGatewayIP: store.homeGatewayIP)
    }

    private var orientation: TopologyOrientation {
        TopologyOrientation(rawValue: orientationRawValue) ?? .defaultValue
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
            Picker("拓扑方向", selection: $orientationRawValue) {
                ForEach(TopologyOrientation.allCases) { orientation in
                    Text(orientation.title).tag(orientation.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 118)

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
        Group {
            switch orientation {
            case .horizontal:
                horizontalTopologyDiagram
            case .vertical:
                verticalTopologyDiagram
            }
        }
        .background(dashboardCardBackground(strength: 0.78))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(DashboardPalette.line.opacity(0.35), lineWidth: 1)
        )
    }

    private var horizontalTopologyDiagram: some View {
        AlwaysVisibleScrollView(axis: .horizontal) {
            HStack(alignment: .center, spacing: 6) {
                deviceColumn

                horizontalHopLink(status: aggregateDeviceStatus, label: "接入")
                    .frame(width: 46)

                ForEach(Array(topologyPath.hops.enumerated()), id: \.element.id) { index, hop in
                    hopNode(hop)
                    if index < topologyPath.links.count {
                        horizontalHopLink(status: topologyPath.links[index].status, label: topologyPath.links[index].label)
                            .frame(width: 50)
                    }
                }
            }
            .padding(10)
            .frame(minHeight: 225, alignment: .center)
        }
        .frame(minHeight: 245)
    }

    private var verticalTopologyDiagram: some View {
        AlwaysVisibleScrollView(axis: .vertical) {
            VStack(alignment: .center, spacing: 8) {
                verticalDeviceGrid

                verticalHopLink(status: aggregateDeviceStatus, label: "接入")
                    .frame(height: 48)

                ForEach(Array(topologyPath.hops.enumerated()), id: \.element.id) { index, hop in
                    verticalHopRow(hop)
                    if index < topologyPath.links.count {
                        verticalHopLink(status: topologyPath.links[index].status, label: topologyPath.links[index].label)
                            .frame(height: 42)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 500, alignment: .top)
        }
        .frame(minHeight: 360)
    }

    private var deviceColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("内网设备")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(DashboardPalette.text)

            if store.devices.isEmpty {
                emptyDeviceNode
            } else {
                ForEach(priorityDevices.prefix(6)) { device in
                    deviceNode(device)
                }
                if priorityDevices.count > 6 {
                    Text("另有 \(priorityDevices.count - 6) 台重点设备")
                        .font(.caption2)
                        .foregroundStyle(DashboardPalette.mutedText)
                }
                if !unconfirmedDevices.isEmpty {
                    unconfirmedGroupNode
                }
            }
        }
        .frame(width: 118, alignment: .leading)
    }

    private var verticalDeviceGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("内网设备")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(DashboardPalette.text)

            if store.devices.isEmpty {
                emptyDeviceNode
                    .frame(width: 180, alignment: .leading)
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 118, maximum: 160), spacing: 8)],
                    alignment: .leading,
                    spacing: 8
                ) {
                    ForEach(priorityDevices.prefix(8)) { device in
                        deviceNode(device)
                            .frame(maxWidth: .infinity)
                    }
                    if !unconfirmedDevices.isEmpty {
                        unconfirmedGroupNode
                            .frame(maxWidth: .infinity)
                    }
                }
                if priorityDevices.count > 8 {
                    Text("另有 \(priorityDevices.count - 8) 台重点设备")
                        .font(.caption2)
                        .foregroundStyle(DashboardPalette.mutedText)
                }
            }
        }
        .frame(maxWidth: 520, alignment: .leading)
    }

    private var emptyDeviceNode: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("暂无设备", systemImage: "desktopcomputer.trianglebadge.exclamationmark")
                .font(.caption)
            Text("刷新后显示")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DashboardPalette.surface.opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var unconfirmedGroupNode: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(color(for: .unconfirmed))
                .frame(width: 7, height: 7)
            Text("未确认设备 \(unconfirmedDevices.count) 台")
                .font(.caption)
                .fontWeight(.semibold)
                .lineLimit(1)
            Spacer(minLength: 4)
            Image(systemName: "info.circle")
                .font(.caption2)
                .foregroundStyle(color(for: .unconfirmed))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(DashboardPalette.surface.opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(color(for: .unconfirmed).opacity(0.38), lineWidth: 1)
        )
        .onHover { isHovering in
            isShowingUnconfirmedDevices = isHovering
        }
        .popover(isPresented: $isShowingUnconfirmedDevices, arrowEdge: .trailing) {
            VStack(alignment: .leading, spacing: 8) {
                Text("未确认设备")
                    .font(.headline)
                ForEach(unconfirmedDevices.prefix(20)) { device in
                    Text(compactDeviceLabel(for: device))
                        .font(.caption)
                        .lineLimit(1)
                }
                if unconfirmedDevices.count > 20 {
                    Text("另有 \(unconfirmedDevices.count - 20) 台")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .frame(width: 220, alignment: .leading)
        }
    }

    private func deviceNode(_ device: GatewayDevice) -> some View {
        let status = TopologyDevicePresentation.linkStatus(isRouted: store.isRouted(device), isBlocked: store.isBlocked(device))
        return HStack(spacing: 7) {
            Circle()
                .fill(color(for: status))
                .frame(width: 7, height: 7)
            Text(compactDeviceLabel(for: device))
                .font(.caption)
                .fontWeight(.semibold)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            if status == .blocked {
                Image(systemName: "nosign")
                    .font(.caption2)
                    .foregroundStyle(color(for: status))
            } else if status == .active {
                Image(systemName: "arrow.right.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(color(for: status))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(DashboardPalette.surface.opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(color(for: status).opacity(0.38), lineWidth: 1)
        )
    }

    private func hopNode(_ hop: TopologyHop) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon(for: hop.kind))
                .font(.body)
                .foregroundStyle(color(for: hop.status))
            Text(hop.title)
                .font(.caption)
                .fontWeight(.semibold)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.82)
            Text(hop.subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
            statusBadge(statusTitle: compactTitle(for: hop.status), status: hop.status)
        }
        .padding(7)
        .frame(width: 92, height: 108)
        .background(DashboardPalette.surface.opacity(0.9))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(color(for: hop.status).opacity(0.42), lineWidth: 1)
        )
    }

    private func verticalHopRow(_ hop: TopologyHop) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon(for: hop.kind))
                .font(.body)
                .foregroundStyle(color(for: hop.status))
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(hop.title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Text(hop.subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            statusBadge(statusTitle: compactTitle(for: hop.status), status: hop.status)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(width: 280, alignment: .leading)
        .background(DashboardPalette.surface.opacity(0.9))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(color(for: hop.status).opacity(0.42), lineWidth: 1)
        )
    }

    private func horizontalHopLink(status: TopologyLinkStatus, label: String) -> some View {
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
            .frame(height: 16)

            Text(label)
                .font(.caption2)
                .foregroundStyle(DashboardPalette.mutedText)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .multilineTextAlignment(.center)
        }
    }

    private func verticalHopLink(status: TopologyLinkStatus, label: String) -> some View {
        HStack(spacing: 8) {
            TimelineView(.animation) { timeline in
                GeometryReader { proxy in
                    let height = proxy.size.height
                    let phase = CGFloat(timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6)
                    ZStack(alignment: .top) {
                        Path { path in
                            path.move(to: CGPoint(x: proxy.size.width / 2, y: 0))
                            path.addLine(to: CGPoint(x: proxy.size.width / 2, y: height))
                        }
                        .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: status == .unconfirmed || status == .inactive ? [6, 5] : []))
                        .foregroundStyle(color(for: status).opacity(status == .inactive ? 0.42 : 0.9))

                        if shouldAnimate(status) {
                            Circle()
                                .fill(color(for: status))
                                .frame(width: 8, height: 8)
                                .offset(x: proxy.size.width / 2 - 4, y: max(0, height - 8) * phase)
                        }

                        if status == .blocked {
                            Image(systemName: "nosign")
                                .foregroundStyle(color(for: status))
                                .offset(x: proxy.size.width / 2 - 8, y: max(0, height / 2 - 8))
                        } else {
                            Image(systemName: "arrow.down")
                                .font(.caption)
                                .foregroundStyle(color(for: status))
                                .offset(x: proxy.size.width / 2 - 6, y: max(0, height - 16))
                        }
                    }
                }
            }
            .frame(width: 26)

            Text(label)
                .font(.caption2)
                .foregroundStyle(DashboardPalette.mutedText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(width: 150)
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

    private var priorityDevices: [GatewayDevice] {
        store.devices.filter { store.isRouted($0) || store.isBlocked($0) }
    }

    private var unconfirmedDevices: [GatewayDevice] {
        store.devices.filter { !store.isRouted($0) && !store.isBlocked($0) }
    }

    private func compactDeviceLabel(for device: GatewayDevice) -> String {
        let note = store.deviceNote(for: device).trimmingCharacters(in: .whitespacesAndNewlines)
        return note.isEmpty ? device.ipAddress : note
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
        statusBadge(statusTitle: status.title, status: status)
    }

    private func statusBadge(statusTitle: String, status: TopologyLinkStatus) -> some View {
        Text(statusTitle)
            .font(.caption2)
            .fontWeight(.bold)
            .foregroundStyle(color(for: status))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color(for: status).opacity(0.12))
            .clipShape(Capsule())
    }

    private func compactTitle(for status: TopologyLinkStatus) -> String {
        switch status {
        case .active:
            return "连通"
        case .unconfirmed:
            return "未确认"
        case .inactive:
            return "未通"
        case .blocked:
            return "阻止"
        }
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

private enum ScrollAxis {
    case horizontal
    case vertical
}

private struct AlwaysVisibleScrollView<Content: View>: NSViewRepresentable {
    let axis: ScrollAxis
    private let content: Content

    init(axis: ScrollAxis, @ViewBuilder content: () -> Content) {
        self.axis = axis
        self.content = content()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.autohidesScrollers = false
        scrollView.scrollerStyle = .legacy
        scrollView.hasHorizontalScroller = axis == .horizontal
        scrollView.hasVerticalScroller = axis == .vertical
        scrollView.horizontalScrollElasticity = axis == .horizontal ? .allowed : .none
        scrollView.verticalScrollElasticity = axis == .vertical ? .allowed : .none

        let hostingView = NSHostingView(rootView: content)
        hostingView.translatesAutoresizingMaskIntoConstraints = true
        hostingView.autoresizingMask = axis == .horizontal ? [.height] : [.width]
        context.coordinator.hostingView = hostingView
        scrollView.documentView = hostingView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        scrollView.hasHorizontalScroller = axis == .horizontal
        scrollView.hasVerticalScroller = axis == .vertical
        scrollView.horizontalScrollElasticity = axis == .horizontal ? .allowed : .none
        scrollView.verticalScrollElasticity = axis == .vertical ? .allowed : .none

        guard let hostingView = context.coordinator.hostingView else {
            return
        }
        hostingView.rootView = content
        hostingView.autoresizingMask = axis == .horizontal ? [.height] : [.width]
        hostingView.layoutSubtreeIfNeeded()
        let fittingSize = hostingView.fittingSize
        let viewportSize = scrollView.contentSize

        switch axis {
        case .horizontal:
            hostingView.setFrameSize(
                NSSize(
                    width: max(fittingSize.width, viewportSize.width),
                    height: max(fittingSize.height, viewportSize.height)
                )
            )
        case .vertical:
            hostingView.setFrameSize(
                NSSize(
                    width: max(fittingSize.width, viewportSize.width),
                    height: max(fittingSize.height, viewportSize.height)
                )
            )
        }
    }

    final class Coordinator {
        var hostingView: NSHostingView<Content>?
    }
}

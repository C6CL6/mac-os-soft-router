import SwiftUI

struct ContentView: View {
    @ObservedObject var store: GatewayStore
    @ObservedObject var licenseStore: LicenseStore
    @State private var selection: NavigationSection? = .dashboard

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section {
                    ForEach(NavigationSection.allCases) { section in
                        NavigationLink(value: section) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(section.title)
                                        .font(.body)
                                    Text(section.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: section.systemImage)
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationTitle("A-tube")
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    brandHeader

                    switch selection ?? .dashboard {
                    case .dashboard:
                        dashboardPage
                    case .topology:
                        TopologyView(store: store)
                    case .diagnostics:
                        DiagnosticsView(store: store)
                    case .devices:
                        devicesPage
                    case .operations:
                        operationsPage
                    case .license:
                        LicenseView(licenseStore: licenseStore)
                    case .logs:
                        logsPage
                    case .help:
                        HelpView()
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                LinearGradient(
                    colors: [DashboardPalette.paper, DashboardPalette.surface.opacity(0.92)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .task {
                if store.status.rawOutput.isEmpty {
                    store.refreshStatus()
                }
            }
        }
    }

    private var brandHeader: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(DashboardPalette.ink)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(DashboardPalette.ink.opacity(0.22), lineWidth: 1)
                    )
                Text("A")
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundStyle(DashboardPalette.surface)
            }
            .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text("Mac OS软路由")
                    .font(.largeTitle)
                    .fontWeight(.semibold)
                Text("出品方：A-tube 的灵感实验室")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                store.refreshStatus()
            } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            .disabled(store.isBusy)
        }
    }

    private var dashboardPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            healthBanner
            statusGrid
            trafficPanel
            quickOperations
        }
    }

    private var healthBanner: some View {
        HStack(alignment: .center, spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(healthColor.opacity(0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(healthColor.opacity(0.62), lineWidth: 1)
                    )
                Circle()
                    .fill(healthColor)
                    .frame(width: 16, height: 16)
                    .shadow(color: healthColor.opacity(0.55), radius: 10)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 5) {
                Text(store.status.health.localizedTitle)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(DashboardPalette.text)
                Text(store.status.health.localizedSummary)
                    .font(.callout)
                    .foregroundStyle(DashboardPalette.mutedText)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 5) {
                Text("当前出口")
                    .font(.caption)
                    .foregroundStyle(DashboardPalette.mutedText)
                Text(store.status.vpnInterface ?? "未检测到")
                    .font(.title3)
                    .fontWeight(.semibold)
                    .foregroundStyle(DashboardPalette.text)
                    .textSelection(.enabled)
            }
        }
        .padding(20)
        .background(dashboardCardBackground(strength: 0.92))
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(healthColor)
                .frame(width: 5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(DashboardPalette.gridLine.opacity(0.9), lineWidth: 1)
        )
    }

    private var statusGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 190), spacing: 12)],
            alignment: .leading,
            spacing: 12
        ) {
            StatusCard(title: "内网接口", value: store.status.lanInterface, systemImage: "cable.connector", accent: normalAccent(for: store.status.lanInterface))
            StatusCard(title: "内网地址", value: store.status.lanIP, systemImage: "network", accent: normalAccent(for: store.status.lanIP))
            StatusCard(title: "内网网段", value: store.status.lanCIDR, systemImage: "number", accent: normalAccent(for: store.status.lanCIDR))
            StatusCard(title: "VPN 出口", value: store.status.vpnInterface, systemImage: "lock.shield", accent: vpnAccent)
            StatusCard(title: "IPv4 转发", value: forwardingText, systemImage: "arrow.triangle.branch", accent: forwardingAccent)
            StatusCard(title: "防火墙规则组", value: store.status.pfAnchor, systemImage: "firewall", accent: normalAccent(for: store.status.pfAnchor))
        }
    }

    private var trafficPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("流量")
                    .font(.headline)
                Spacer()
                Text("自上次刷新后累计")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                metricTile(title: "对内接收", value: store.trafficSnapshot.inboundText, icon: "arrow.down.left.circle", accent: DashboardPalette.accent)
                metricTile(title: "对外发送", value: store.trafficSnapshot.outboundText, icon: "arrow.up.right.circle", accent: DashboardPalette.snakeHead)
                metricTile(title: "经过网关", value: "\(store.routedDevices.count) / \(store.devices.count) 台", icon: "desktopcomputer.and.macbook", accent: DashboardPalette.warning)
            }
        }
        .padding(14)
        .background(dashboardCardBackground(strength: 0.72))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(DashboardPalette.gridLine.opacity(0.65), lineWidth: 1)
        )
    }

    private var devicesPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("设备", subtitle: "正在经过网关来自 pf state 近似识别；仅内网可见表示设备在同网段出现，但未确认正在走软路由。")

            if store.devices.isEmpty {
                emptyState(icon: "desktopcomputer.trianglebadge.exclamationmark", title: "暂未识别到设备", message: "请刷新状态；如果客户端刚刚切到 Mac mini 网关，可能需要几秒钟才会出现在列表里。")
            } else {
                deviceGroup(title: "正在经过网关", subtitle: "这些 IP 近期出现在 pf 转发状态里", devices: store.routedDevices, emptyText: "暂未确认有设备正在经过软路由")
                deviceGroup(title: "仅内网可见 / 未确认", subtitle: "这些设备在同网段可见，但未确认正在走软路由", devices: store.lanOnlyDevices, emptyText: "没有其它内网设备")
            }
        }
    }

    private func deviceGroup(title: String, subtitle: String, devices: [GatewayDevice], emptyText: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(devices.count) 台")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if devices.isEmpty {
                Text(emptyText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(.regularMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                VStack(spacing: 8) {
                    ForEach(devices) { device in
                        deviceRow(device)
                    }
                }
            }
        }
    }

    private func deviceRow(_ device: GatewayDevice) -> some View {
        HStack(spacing: 12) {
            Image(systemName: store.isRouted(device) ? "network" : "display")
                .foregroundStyle(store.isRouted(device) ? .green : .secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(device.ipAddress)
                    .font(.headline)
                    .textSelection(.enabled)
                Text(device.macAddress ?? "MAC 未知")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("备注")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                TextField("设备名称", text: Binding(
                    get: { store.deviceNote(for: device) },
                    set: { store.setDeviceNote($0, for: device) }
                ))
                .textFieldStyle(.roundedBorder)
                .frame(width: 170)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Text(store.isBlocked(device) ? "已阻止" : (store.isRouted(device) ? "经过网关" : "未确认"))
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(store.isBlocked(device) ? .red : (store.isRouted(device) ? .green : .secondary))
                Text(device.durationText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button {
                store.setDevice(device, allowed: store.isBlocked(device))
            } label: {
                Label(store.isBlocked(device) ? "允许" : "阻止", systemImage: store.isBlocked(device) ? "checkmark.shield" : "hand.raised.fill")
            }
            .buttonStyle(.bordered)
            .disabled(store.isBusy || !licenseStore.gatewayControlsEnabled)
        }
        .padding(12)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var operationsPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("操作", subtitle: "启动、停止和开机自启需要管理员授权。")
            operationsButtons(includeStartupControls: true)
            commandMessage
            pathPanel
        }
    }

    private var logsPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("日志", subtitle: "显示状态脚本输出和最近网关日志。")
            outputPanel
        }
    }

    private var quickOperations: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("常用操作")
                .font(.headline)
            operationsButtons(includeStartupControls: false)
            commandMessage
        }
    }

    private func operationsButtons(includeStartupControls: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            operationPanel(title: "网关控制", subtitle: "刷新当前状态，或启动 / 停止软路由。") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Button {
                            store.refreshStatus()
                        } label: {
                            Label("刷新状态", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            store.startGateway()
                        } label: {
                            Label("启动网关", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(DashboardPalette.green)
                        .disabled(!licenseStore.gatewayControlsEnabled)

                        Button(role: .destructive) {
                            store.stopGateway()
                        } label: {
                            Label("停止网关", systemImage: "stop.fill")
                        }
                        .buttonStyle(.bordered)
                        .tint(DashboardPalette.brick)
                        .disabled(!licenseStore.gatewayControlsEnabled)
                    }
                    licenseGateMessage
                }
            }

            if includeStartupControls {
                operationPanel(title: "开机自启", subtitle: "把网关服务安装到系统启动项，或从启动项移除。") {
                    HStack(spacing: 10) {
                        Button {
                            store.installLaunchd()
                        } label: {
                        Label("安装开机自启", systemImage: "bolt.badge.automatic")
                    }
                    .buttonStyle(.bordered)
                    .disabled(!licenseStore.gatewayControlsEnabled)

                    Button(role: .destructive) {
                        store.uninstallLaunchd()
                        } label: {
                            Label("卸载开机自启", systemImage: "xmark.circle")
                    }
                    .buttonStyle(.bordered)
                    .tint(DashboardPalette.brick)
                    .disabled(!licenseStore.gatewayControlsEnabled)
                }
            }
        }
        }
        .disabled(store.isBusy)
    }

    private var licenseGateMessage: some View {
        Group {
            if !licenseStore.gatewayControlsEnabled {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                    Text("试用已结束。请在“授权”页输入授权码，或由管理员临时关闭收费限制。")
                }
                .font(.caption)
                .foregroundStyle(DashboardPalette.brick)
            }
        }
    }

    private func operationPanel<Content: View>(title: String, subtitle: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(DashboardPalette.text)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(DashboardPalette.mutedText)
            }
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(DashboardPalette.surface.opacity(0.82))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(DashboardPalette.line.opacity(0.32), lineWidth: 1)
        )
    }

    private var commandMessage: some View {
        VStack(alignment: .leading, spacing: 6) {
            if store.isBusy {
                ProgressView("正在执行命令...")
                    .controlSize(.small)
            }

            Text(store.lastMessage)
                .font(.callout)
                .foregroundStyle(.secondary)

            if let lastError = store.lastError {
                Text(lastError)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }
        }
    }

    private var pathPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("运行目录")
                .font(.headline)
            Text(store.gatewayPath)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private var outputPanel: some View {
        Text(store.status.rawOutput.isEmpty ? "暂无状态输出。" : store.status.rawOutput)
            .font(.system(.body, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.title)
                .fontWeight(.semibold)
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private func metricTile(title: String, value: String, icon: String, accent: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(accent)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(DashboardPalette.mutedText)
                Text(value)
                    .font(.title3)
                    .fontWeight(.semibold)
                    .foregroundStyle(DashboardPalette.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DashboardPalette.boardBackground.opacity(0.76))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(accent.opacity(0.28), lineWidth: 1)
        )
    }

    private func emptyState(icon: String, title: String, message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var forwardingText: String {
        switch store.status.ipv4Forwarding {
        case "1":
            return "已开启"
        case "0":
            return "未开启"
        case let value?:
            return value
        case nil:
            return "未知"
        }
    }

    private func normalAccent(for value: String?) -> Color {
        guard let value, !value.isEmpty else {
            return DashboardPalette.mutedText
        }
        return DashboardPalette.green
    }

    private var vpnAccent: Color {
        guard let vpnInterface = store.status.vpnInterface, !vpnInterface.isEmpty else {
            return DashboardPalette.mutedText
        }
        return vpnInterface.hasPrefix("utun") ? DashboardPalette.green : DashboardPalette.warning
    }

    private var forwardingAccent: Color {
        switch store.status.ipv4Forwarding {
        case "1":
            return DashboardPalette.green
        case "0":
            return DashboardPalette.brick
        case .some:
            return DashboardPalette.warning
        case nil:
            return DashboardPalette.mutedText
        }
    }

    private var healthColor: Color {
        switch store.status.health {
        case .active:
            return DashboardPalette.snakeHead
        case .partial:
            return DashboardPalette.warning
        case .inactive:
            return DashboardPalette.food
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

enum DashboardPalette {
    static let paper = Color(red: 238 / 255, green: 232 / 255, blue: 220 / 255)
    static let surface = Color(red: 251 / 255, green: 248 / 255, blue: 241 / 255)
    static let ink = Color(red: 43 / 255, green: 39 / 255, blue: 34 / 255)
    static let muted = Color(red: 104 / 255, green: 97 / 255, blue: 87 / 255)
    static let brick = Color(red: 145 / 255, green: 63 / 255, blue: 48 / 255)
    static let brickDark = Color(red: 113 / 255, green: 49 / 255, blue: 37 / 255)
    static let green = Color(red: 66 / 255, green: 98 / 255, blue: 85 / 255)
    static let greenSoft = Color(red: 217 / 255, green: 226 / 255, blue: 212 / 255)
    static let line = Color(red: 139 / 255, green: 132 / 255, blue: 121 / 255)
    static let focus = Color(red: 199 / 255, green: 123 / 255, blue: 97 / 255)

    static let background = paper
    static let boardBackground = surface
    static let gridLine = line
    static let snakeHead = green
    static let snakeBody = greenSoft
    static let food = brick
    static let text = ink
    static let mutedText = muted
    static let accent = brick
    static let warning = focus
}

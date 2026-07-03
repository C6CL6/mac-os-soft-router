import SwiftUI

struct ContentView: View {
    @ObservedObject var store: GatewayStore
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
                    case .devices:
                        devicesPage
                    case .operations:
                        operationsPage
                    case .logs:
                        logsPage
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .textBackgroundColor).opacity(0.35))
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
                    .fill(healthColor.opacity(0.16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(healthColor.opacity(0.35), lineWidth: 1)
                    )
                Text("A")
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundStyle(healthColor)
            }
            .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 4) {
                Text("A-tube Gateway")
                    .font(.largeTitle)
                    .fontWeight(.semibold)
                Text("Mac mini 家庭 VPN 网关控制台")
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
        HStack(alignment: .center, spacing: 16) {
            Circle()
                .fill(healthColor)
                .frame(width: 18, height: 18)
                .shadow(color: healthColor.opacity(0.35), radius: 8)

            VStack(alignment: .leading, spacing: 4) {
                Text(store.status.health.localizedTitle)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                Text(store.status.health.localizedSummary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text("当前出口")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(store.status.vpnInterface ?? "未检测到")
                    .font(.title3)
                    .fontWeight(.semibold)
                    .textSelection(.enabled)
            }
        }
        .padding(18)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var statusGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 190), spacing: 12)],
            alignment: .leading,
            spacing: 12
        ) {
            StatusCard(title: "内网接口", value: store.status.lanInterface, systemImage: "cable.connector")
            StatusCard(title: "内网地址", value: store.status.lanIP, systemImage: "network")
            StatusCard(title: "内网网段", value: store.status.lanCIDR, systemImage: "number")
            StatusCard(title: "VPN 出口", value: store.status.vpnInterface, systemImage: "lock.shield")
            StatusCard(title: "IPv4 转发", value: forwardingText, systemImage: "arrow.triangle.branch")
            StatusCard(title: "PF 锚点", value: store.status.pfAnchor, systemImage: "firewall")
        }
    }

    private var trafficPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("粗略流量")
                    .font(.headline)
                Spacer()
                Text("累计读数，非精确审计")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                metricTile(title: "对内接收", value: store.trafficSnapshot.inboundText, icon: "arrow.down.left.circle")
                metricTile(title: "对外发送", value: store.trafficSnapshot.outboundText, icon: "arrow.up.right.circle")
                metricTile(title: "近似设备", value: "\(store.devices.count) 台", icon: "desktopcomputer.and.macbook")
            }
        }
    }

    private var devicesPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("设备", subtitle: "通过 ARP 表近似识别，表示近期在内网可见；可按 IP 阻止或允许通过软路由。")

            if store.devices.isEmpty {
                emptyState(icon: "desktopcomputer.trianglebadge.exclamationmark", title: "暂未识别到活跃设备", message: "请刷新状态；如果客户端刚刚切到 Mac mini 网关，可能需要几秒钟才会出现在列表里。")
            } else {
                VStack(spacing: 8) {
                    ForEach(store.devices) { device in
                        HStack(spacing: 12) {
                            Image(systemName: "display")
                                .foregroundStyle(.secondary)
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
                            Spacer()
                            VStack(alignment: .trailing, spacing: 6) {
                                Text(store.isBlocked(device) ? "已阻止" : "允许中")
                                    .font(.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(store.isBlocked(device) ? .red : .green)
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
                            .disabled(store.isBusy)
                        }
                        .padding(12)
                        .background(.regularMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }

    private var operationsPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("操作", subtitle: "启动、停止和开机自启需要管理员授权。")
            operationsButtons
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
            operationsButtons
            commandMessage
        }
    }

    private var operationsButtons: some View {
        HStack(spacing: 10) {
            Button {
                store.refreshStatus()
            } label: {
                Label("刷新状态", systemImage: "arrow.clockwise")
            }

            Button {
                store.startGateway()
            } label: {
                Label("启动网关", systemImage: "play.fill")
            }

            Button(role: .destructive) {
                store.stopGateway()
            } label: {
                Label("停止网关", systemImage: "stop.fill")
            }

            Divider()
                .frame(height: 22)

            Button {
                store.installLaunchd()
            } label: {
                Label("安装开机自启", systemImage: "bolt.badge.automatic")
            }

            Button(role: .destructive) {
                store.uninstallLaunchd()
            } label: {
                Label("卸载开机自启", systemImage: "xmark.circle")
            }
        }
        .disabled(store.isBusy)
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

    private func metricTile(title: String, value: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.title3)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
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

    private var healthColor: Color {
        switch store.status.health {
        case .active:
            return .green
        case .partial:
            return .orange
        case .inactive:
            return .red
        }
    }
}

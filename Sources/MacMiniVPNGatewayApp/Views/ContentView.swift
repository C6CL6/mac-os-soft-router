import SwiftUI

struct ContentView: View {
    @ObservedObject var store: GatewayStore

    var body: some View {
        NavigationSplitView {
            List {
                Label("Dashboard", systemImage: "gauge.with.dots.needle.67percent")
                Label("Operations", systemImage: "switch.2")
                Label("Logs", systemImage: "doc.text")
            }
            .listStyle(.sidebar)
            .navigationTitle("Gateway")
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    statusGrid
                    operations
                    outputPanel
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .task {
                if store.status.rawOutput.isEmpty {
                    store.refreshStatus()
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Mac Mini VPN Gateway")
                .font(.largeTitle)
                .fontWeight(.semibold)
            Text(store.gatewayPath)
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }

    private var statusGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.adaptive(minimum: 220), spacing: 12)
            ],
            alignment: .leading,
            spacing: 12
        ) {
            StatusCard(title: "LAN Interface", value: store.status.lanInterface, systemImage: "cable.connector")
            StatusCard(title: "LAN IP", value: store.status.lanIP, systemImage: "network")
            StatusCard(title: "LAN CIDR", value: store.status.lanCIDR, systemImage: "number")
            StatusCard(title: "VPN Interface", value: store.status.vpnInterface, systemImage: "lock.shield")
            StatusCard(title: "IPv4 Forwarding", value: store.status.ipv4Forwarding, systemImage: "arrow.triangle.branch")
            StatusCard(title: "PF Anchor", value: store.status.pfAnchor, systemImage: "firewall")
        }
    }

    private var operations: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Operations")
                .font(.headline)

            HStack(spacing: 10) {
                Button {
                    store.refreshStatus()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }

                Button {
                    store.startGateway()
                } label: {
                    Label("Start", systemImage: "play.fill")
                }

                Button(role: .destructive) {
                    store.stopGateway()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                }

                Divider()
                    .frame(height: 22)

                Button {
                    store.installLaunchd()
                } label: {
                    Label("Install Auto Start", systemImage: "bolt.badge.automatic")
                }

                Button(role: .destructive) {
                    store.uninstallLaunchd()
                } label: {
                    Label("Uninstall Auto Start", systemImage: "xmark.circle")
                }
            }
            .disabled(store.isBusy)

            if store.isBusy {
                ProgressView("Running command...")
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

    private var outputPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Status Output")
                .font(.headline)

            Text(store.status.rawOutput.isEmpty ? "No status output yet." : store.status.rawOutput)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}

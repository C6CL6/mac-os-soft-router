import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: GatewayStore
    @ObservedObject var licenseStore: LicenseStore

    var body: some View {
        Form {
            #if INTERNAL_BUILD && !ALIPAY_SANDBOX_PAYMENT
            Section("授权与收费") {
                Toggle("启用收费限制", isOn: Binding(
                    get: { licenseStore.billingGateEnabled },
                    set: { licenseStore.billingGateEnabled = $0 }
                ))
                Text(licenseStore.state.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            #endif

            Section("网关运行目录") {
                TextField("Gateway path", text: $store.gatewayPath)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Button("重置为当前运行目录") {
                        store.resetGatewayPath()
                    }
                    Spacer()
                    Button("刷新") {
                        store.refreshStatus()
                    }
                }
            }
        }
    }
}

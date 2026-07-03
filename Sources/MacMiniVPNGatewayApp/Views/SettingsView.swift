import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: GatewayStore

    var body: some View {
        Form {
            Section("Gateway Runtime Directory") {
                TextField("Gateway path", text: $store.gatewayPath)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Button("Reset to Current Runtime Directory") {
                        store.resetGatewayPath()
                    }
                    Spacer()
                    Button("Refresh") {
                        store.refreshStatus()
                    }
                }
            }
        }
    }
}

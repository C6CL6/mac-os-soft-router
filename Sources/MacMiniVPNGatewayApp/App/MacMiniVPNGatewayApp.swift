import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}

@main
struct MacMiniVPNGatewayApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = GatewayStore()

    var body: some Scene {
        WindowGroup("Mac Mini VPN Gateway") {
            ContentView(store: store)
                .frame(minWidth: 820, minHeight: 620)
        }
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Refresh Status") {
                    store.refreshStatus()
                }
                .keyboardShortcut("r", modifiers: [.command])
            }
        }

        Settings {
            SettingsView(store: store)
                .frame(width: 560)
                .padding()
        }
    }
}

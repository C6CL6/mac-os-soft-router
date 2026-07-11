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
    @StateObject private var licenseStore = LicenseStore()

    var body: some Scene {
        WindowGroup("Mac OS软路由") {
            ContentView(store: store, licenseStore: licenseStore)
                .frame(minWidth: 820, minHeight: 620)
        }
        .commands {
            CommandGroup(after: .appInfo) {
                Button("刷新状态") {
                    store.refreshStatus()
                }
                .keyboardShortcut("r", modifiers: [.command])
            }
        }

        Settings {
            SettingsView(store: store, licenseStore: licenseStore)
                .frame(width: 560)
                .padding()
        }
    }
}

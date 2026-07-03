import Foundation

@MainActor
final class GatewayStore: ObservableObject {
    private let gatewayPathKey = "gatewayPath"

    @Published var gatewayPath: String {
        didSet {
            UserDefaults.standard.set(gatewayPath, forKey: gatewayPathKey)
        }
    }

    @Published var status: GatewayStatus = .empty
    @Published var isBusy = false
    @Published var lastMessage = "Ready."
    @Published var lastError: String?

    init() {
        let savedPath = UserDefaults.standard.string(forKey: gatewayPathKey)
        let defaultPath = GatewayService.defaultGatewayPath()
        if defaultPath == GatewayService.installedGatewayPath,
           savedPath == nil || savedPath == GatewayService.localGatewayPath {
            self.gatewayPath = defaultPath
            UserDefaults.standard.set(defaultPath, forKey: gatewayPathKey)
        } else {
            self.gatewayPath = savedPath ?? defaultPath
        }
    }

    var service: GatewayService {
        GatewayService(gatewayPath: gatewayPath)
    }

    func resetGatewayPath() {
        gatewayPath = GatewayService.defaultGatewayPath()
        refreshStatus()
    }

    func refreshStatus() {
        run(label: "Refresh Status") {
            let newStatus = try service.status()
            status = newStatus
            lastMessage = "Status refreshed."
        }
    }

    func startGateway() {
        runPrivileged(.start, successMessage: "Gateway start command completed.")
    }

    func stopGateway() {
        runPrivileged(.stop, successMessage: "Gateway stop command completed.")
    }

    func installLaunchd() {
        runPrivileged(.installLaunchd, successMessage: "Auto start install command completed.")
    }

    func uninstallLaunchd() {
        runPrivileged(.uninstallLaunchd, successMessage: "Auto start uninstall command completed.")
    }

    private func run(label: String, operation: () throws -> Void) {
        guard !isBusy else {
            return
        }

        isBusy = true
        lastError = nil

        defer {
            isBusy = false
        }

        do {
            try operation()
        } catch {
            lastError = error.localizedDescription
            lastMessage = "\(label) failed."
        }
    }

    private func runPrivileged(_ script: GatewayScript, successMessage: String) {
        run(label: script.displayName) {
            let result = try service.runPrivileged(script)
            if result.succeeded {
                lastMessage = successMessage
                refreshStatus()
            } else {
                lastError = result.combinedOutput.isEmpty ? "Command exited with code \(result.exitCode)." : result.combinedOutput
                lastMessage = "\(script.displayName) failed."
            }
        }
    }
}

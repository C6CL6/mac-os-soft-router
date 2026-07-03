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
    @Published var devices: [GatewayDevice] = []
    @Published var blockedIPs: Set<String> = []
    @Published var trafficSnapshot: TrafficSnapshot = .empty
    @Published var isBusy = false
    @Published var lastMessage = "就绪。"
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
        run(label: "刷新状态") {
            try refreshData()
            lastMessage = "状态已刷新。"
        }
    }

    func startGateway() {
        runPrivileged(.start, successMessage: "网关启动命令已完成。")
    }

    func stopGateway() {
        runPrivileged(.stop, successMessage: "网关停止命令已完成。")
    }

    func installLaunchd() {
        runPrivileged(.installLaunchd, successMessage: "开机自启安装命令已完成。")
    }

    func uninstallLaunchd() {
        runPrivileged(.uninstallLaunchd, successMessage: "开机自启卸载命令已完成。")
    }


    func isBlocked(_ device: GatewayDevice) -> Bool {
        blockedIPs.contains(device.ipAddress)
    }

    func setDevice(_ device: GatewayDevice, allowed: Bool) {
        run(label: allowed ? "允许设备" : "阻止设备") {
            let result = try service.setDevice(device.ipAddress, allowed: allowed)
            if result.succeeded {
                try refreshData()
                lastMessage = allowed ? "已允许设备：\(device.ipAddress)" : "已阻止设备：\(device.ipAddress)"
            } else {
                lastError = result.combinedOutput.isEmpty ? "命令退出码：\(result.exitCode)。" : result.combinedOutput
                lastMessage = allowed ? "允许设备失败。" : "阻止设备失败。"
            }
        }
    }

    private func refreshData() throws {
        let newStatus = try service.status()
        status = newStatus
        devices = service.approximateDevices(for: newStatus)
        blockedIPs = service.blockedIPs()
        trafficSnapshot = service.trafficSnapshot(for: newStatus)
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
            lastMessage = "\(label)失败。"
        }
    }

    private func runPrivileged(_ script: GatewayScript, successMessage: String) {
        run(label: script.displayName) {
            let result = try service.runPrivileged(script)
            if result.succeeded {
                try refreshData()
                lastMessage = successMessage
            } else {
                lastError = result.combinedOutput.isEmpty ? "命令退出码：\(result.exitCode)。" : result.combinedOutput
                lastMessage = "\(script.displayName)失败。"
            }
        }
    }
}

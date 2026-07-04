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
    @Published var routedClientIPs: Set<String> = []
    @Published var trafficSnapshot: TrafficSnapshot = .empty
    @Published var homeGatewayIP: String?
    @Published var diagnosticRun: DiagnosticRun?
    @Published var isRunningDiagnostics = false
    @Published var rerunningDiagnosticItems: Set<String> = []
    @Published var diagnosticError: String?
    @Published private(set) var deviceNotes: [String: String] = DeviceNotes.load()
    @Published var isBusy = false

    private var trafficBaseline: TrafficSnapshot?
    private var trafficTimer: Timer?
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

    deinit {
        trafficTimer?.invalidate()
    }

    func refreshStatus() {
        run(label: "刷新状态") {
            try refreshData(resetTrafficBaseline: true, allowAdministratorPrompt: false)
            lastMessage = "状态已刷新，流量已清零。"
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

    func runDiagnostics() {
        guard !isRunningDiagnostics else {
            return
        }
        isRunningDiagnostics = true
        diagnosticError = nil
        let statusSnapshot = status
        let service = DiagnosticService()

        Task {
            let run = await service.run(status: statusSnapshot)
            await MainActor.run {
                diagnosticRun = run
                isRunningDiagnostics = false
                lastMessage = "诊断已完成。"
            }
        }
    }



    func rerunLatencyDiagnostic(target: String) {
        rerunDiagnosticItem("latency:\(target)") { service in
            .latency(service.runLatency(target: target))
        }
    }

    func rerunDNSDiagnostic(domain: String) {
        rerunDiagnosticItem("dns:\(domain)") { service in
            .dns(service.runDNS(domain: domain))
        }
    }

    func rerunDownloadDiagnostic() {
        rerunDiagnosticItem("download") { service in
            await .download(service.runDownload())
        }
    }

    func rerunUploadDiagnostic() {
        rerunDiagnosticItem("upload") { service in
            await .upload(service.runUpload())
        }
    }

    func rerunIPv6Diagnostic() {
        rerunDiagnosticItem("ipv6") { service in
            .ipv6(service.runIPv6Risk())
        }
    }

    private func rerunDiagnosticItem(_ key: String, operation: @escaping (DiagnosticService) async -> DiagnosticUpdate) {
        guard !rerunningDiagnosticItems.contains(key), let currentRun = diagnosticRun else {
            return
        }
        rerunningDiagnosticItems.insert(key)
        let service = DiagnosticService()

        Task {
            let update = await operation(service)
            await MainActor.run {
                diagnosticRun = Self.applyDiagnosticUpdate(update, to: currentRun)
                rerunningDiagnosticItems.remove(key)
                lastMessage = "单项诊断已更新。"
            }
        }
    }

    private static func applyDiagnosticUpdate(_ update: DiagnosticUpdate, to run: DiagnosticRun) -> DiagnosticRun {
        switch update {
        case .latency(let result):
            var results = run.latencyResults.filter { $0.target != result.target }
            results.append(result)
            results.sort { $0.target.localizedStandardCompare($1.target) == .orderedAscending }
            return run.replacing(latencyResults: results, detail: "== Ping \(result.target) ==\n\(result.rawOutput)")
        case .dns(let result):
            var results = run.dnsResults.filter { $0.domain != result.domain }
            results.append(result)
            results.sort { $0.domain.localizedStandardCompare($1.domain) == .orderedAscending }
            return run.replacing(dnsResults: results, detail: "== DNS \(result.domain) ==\n\(result.rawOutput)")
        case .download(let result):
            return run.replacing(downloadResult: result, detail: "== Download test ==\n\(result.message)")
        case .upload(let result):
            return run.replacing(uploadResult: result, detail: "== Upload test ==\n\(result.message)")
        case .ipv6(let result):
            return run.replacing(ipv6Risk: result, detail: "== IPv6 route ==\n\(result.message)")
        }
    }

    func isBlocked(_ device: GatewayDevice) -> Bool {
        blockedIPs.contains(device.ipAddress)
    }

    func isRouted(_ device: GatewayDevice) -> Bool {
        routedClientIPs.contains(device.ipAddress)
    }

    func deviceNote(for device: GatewayDevice) -> String {
        DeviceNotes.note(for: device, in: deviceNotes)
    }

    func setDeviceNote(_ note: String, for device: GatewayDevice) {
        var updated = deviceNotes
        DeviceNotes.set(note, for: device, in: &updated)
        deviceNotes = updated
        DeviceNotes.save(updated)
    }

    var routedDevices: [GatewayDevice] {
        devices.filter { routedClientIPs.contains($0.ipAddress) }
    }

    var lanOnlyDevices: [GatewayDevice] {
        devices.filter { !routedClientIPs.contains($0.ipAddress) }
    }

    func setDevice(_ device: GatewayDevice, allowed: Bool) {
        run(label: allowed ? "允许设备" : "阻止设备") {
            let result = try service.setDevice(device.ipAddress, allowed: allowed)
            if result.succeeded {
                try refreshData(resetTrafficBaseline: false, allowAdministratorPrompt: true)
                lastMessage = allowed ? "已允许设备：\(device.ipAddress)" : "已阻止设备：\(device.ipAddress)"
            } else {
                lastError = result.combinedOutput.isEmpty ? "命令退出码：\(result.exitCode)。" : result.combinedOutput
                lastMessage = allowed ? "允许设备失败。" : "阻止设备失败。"
            }
        }
    }

    private func refreshData(resetTrafficBaseline: Bool, allowAdministratorPrompt: Bool) throws {
        let newStatus = try service.status()
        let currentTraffic = service.trafficSnapshot(for: newStatus)
        let detectedHomeGateway = service.defaultHomeGateway(for: newStatus)
        let detectedRoutedIPs = service.routedClientIPsIfAvailable(for: newStatus, allowAdministratorPrompt: allowAdministratorPrompt)
        let routedIPs = detectedRoutedIPs ?? routedClientIPs
        let mergedDevices = Self.mergeRoutedClients(routedIPs, into: service.approximateDevices(for: newStatus))

        var updatedNotes = deviceNotes
        DeviceNotes.migrateTemporaryIPNotes(for: mergedDevices, in: &updatedNotes)
        if updatedNotes != deviceNotes {
            deviceNotes = updatedNotes
            DeviceNotes.save(updatedNotes)
        }

        status = newStatus
        homeGatewayIP = detectedHomeGateway
        devices = mergedDevices
        blockedIPs = service.blockedIPs()
        routedClientIPs = routedIPs

        if resetTrafficBaseline || trafficBaseline == nil {
            trafficBaseline = currentTraffic
            trafficSnapshot = .empty
        } else {
            trafficSnapshot = currentTraffic.subtracting(trafficBaseline ?? .empty)
        }

        scheduleTrafficUpdates()
    }

    private func updateTrafficFromBaseline() {
        guard let baseline = trafficBaseline else {
            return
        }
        trafficSnapshot = service.trafficSnapshot(for: status).subtracting(baseline)
        refreshDynamicDeviceState()
    }

    private func refreshDynamicDeviceState() {
        guard let routedIPs = service.routedClientIPsIfAvailable(for: status, allowAdministratorPrompt: false) else {
            return
        }

        let mergedDevices = Self.mergeRoutedClients(routedIPs, into: service.approximateDevices(for: status))
        var updatedNotes = deviceNotes
        DeviceNotes.migrateTemporaryIPNotes(for: mergedDevices, in: &updatedNotes)
        if updatedNotes != deviceNotes {
            deviceNotes = updatedNotes
            DeviceNotes.save(updatedNotes)
        }

        devices = mergedDevices
        routedClientIPs = routedIPs
        blockedIPs = service.blockedIPs()
    }

    private func scheduleTrafficUpdates() {
        trafficTimer?.invalidate()
        trafficTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateTrafficFromBaseline()
            }
        }
    }

    private static func mergeRoutedClients(_ routedIPs: Set<String>, into devices: [GatewayDevice], now: Date = Date()) -> [GatewayDevice] {
        var devicesByIP = Dictionary(uniqueKeysWithValues: devices.map { ($0.ipAddress, $0) })
        for ip in routedIPs where devicesByIP[ip] == nil {
            devicesByIP[ip] = GatewayDevice(id: ip, ipAddress: ip, macAddress: nil, firstSeen: now, lastSeen: now)
        }
        return devicesByIP.values.sorted { $0.ipAddress.localizedStandardCompare($1.ipAddress) == .orderedAscending }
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
                try refreshData(resetTrafficBaseline: script == .start, allowAdministratorPrompt: true)
                lastMessage = successMessage
            } else {
                lastError = result.combinedOutput.isEmpty ? "命令退出码：\(result.exitCode)。" : result.combinedOutput
                lastMessage = "\(script.displayName)失败。"
            }
        }
    }
}

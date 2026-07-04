import Foundation

struct GatewayService {
    static let installedGatewayPath = "/Library/Application Support/Mac Mini VPN Gateway/runtime"
    static let localGatewayPath = "/Volumes/长城/codex练习/mac-mini-anycast-gateway"

    static func defaultGatewayPath(fileManager: FileManager = .default) -> String {
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: installedGatewayPath, isDirectory: &isDirectory), isDirectory.boolValue {
            return installedGatewayPath
        }
        return localGatewayPath
    }

    var gatewayPath: String
    var commandRunner: CommandRunning = CommandRunner()
    var privilegedRunner: PrivilegedCommandRunning = PrivilegedCommandRunner()
    var fileManager: FileManager = .default

    func scriptPath(_ script: GatewayScript) -> String {
        URL(fileURLWithPath: gatewayPath)
            .appendingPathComponent("bin")
            .appendingPathComponent(script.rawValue)
            .path
    }

    func validate(script: GatewayScript) throws {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: gatewayPath, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw GatewayValidationError.missingGatewayDirectory(gatewayPath)
        }

        let path = scriptPath(script)
        guard fileManager.fileExists(atPath: path) else {
            throw GatewayValidationError.missingScript(path)
        }
    }

    func status() throws -> GatewayStatus {
        try validate(script: .status)
        let result = try commandRunner.run("/bin/sh", arguments: [scriptPath(.status)])
        return GatewayStatus(rawOutput: result.combinedOutput)
    }

    func approximateDevices(for status: GatewayStatus, now: Date = Date()) -> [GatewayDevice] {
        guard let lanCIDR = status.lanCIDR else {
            return []
        }

        guard let result = try? commandRunner.run("/usr/sbin/arp", arguments: ["-an"]), result.succeeded else {
            return []
        }

        return Self.parseARPDevices(output: result.combinedOutput, lanCIDR: lanCIDR, now: now)
    }

    static func parseARPDevices(output: String, lanCIDR: String, now: Date = Date()) -> [GatewayDevice] {
        let prefix = ipv4Prefix(from: lanCIDR)

        var devicesByIP: [String: GatewayDevice] = [:]

        for line in output.components(separatedBy: .newlines) {
            guard let ipRangeStart = line.range(of: "(")?.upperBound,
                  let ipRangeEnd = line[ipRangeStart...].range(of: ")")?.lowerBound else {
                continue
            }

            let ip = String(line[ipRangeStart..<ipRangeEnd])
            guard prefix.isEmpty || ip.hasPrefix(prefix) else {
                continue
            }

            let mac = line.components(separatedBy: " at ").dropFirst().first?.components(separatedBy: " ").first
            devicesByIP[ip] = GatewayDevice(id: ip, ipAddress: ip, macAddress: mac, firstSeen: now, lastSeen: now)
        }

        return devicesByIP.values
            .sorted { $0.ipAddress.localizedStandardCompare($1.ipAddress) == .orderedAscending }
    }

    private static func ipv4Prefix(from cidr: String) -> String {
        let address = cidr.components(separatedBy: "/").first ?? cidr
        var parts = address.components(separatedBy: ".")
        guard parts.count == 4 else {
            return ""
        }
        parts.removeLast()
        return parts.joined(separator: ".") + "."
    }



    func routedClientIPs(for status: GatewayStatus, allowAdministratorPrompt: Bool = false) -> Set<String> {
        routedClientIPsIfAvailable(for: status, allowAdministratorPrompt: allowAdministratorPrompt) ?? []
    }

    func routedClientIPsIfAvailable(for status: GatewayStatus, allowAdministratorPrompt: Bool = false) -> Set<String>? {
        guard let pfAnchor = status.pfAnchor, let lanCIDR = status.lanCIDR else {
            return []
        }

        if let result = try? commandRunner.run("/sbin/pfctl", arguments: ["-a", pfAnchor, "-s", "state"]), result.succeeded {
            return Set(Self.parseRoutedClientIPs(output: result.combinedOutput, lanCIDR: lanCIDR))
        }

        if let cached = cachedRoutedClientIPs(for: status) {
            return cached
        }

        guard allowAdministratorPrompt else {
            return nil
        }

        let command = "/sbin/pfctl -a \(PrivilegedCommandRunner.shellQuoted(pfAnchor)) -s state"
        guard let result = try? privilegedRunner.runShellCommandAsAdministrator(command), result.succeeded else {
            return nil
        }

        return Set(Self.parseRoutedClientIPs(output: result.combinedOutput, lanCIDR: lanCIDR))
    }

    static func parseRoutedClientIPs(output: String, lanCIDR: String) -> [String] {
        let prefix = ipv4Prefix(from: lanCIDR)
        var routed: Set<String> = []

        for token in output.split(whereSeparator: { !(($0 >= "0" && $0 <= "9") || $0 == ".") }) {
            let candidate = String(token)
            if isValidIPv4(candidate), prefix.isEmpty || candidate.hasPrefix(prefix) {
                routed.insert(candidate)
            }
        }

        return routed.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func routedClientsCachePath() -> String {
        URL(fileURLWithPath: gatewayPath)
            .appendingPathComponent("routed_clients.state")
            .path
    }

    func cachedRoutedClientIPs(for status: GatewayStatus, now: Date = Date()) -> Set<String>? {
        guard let lanCIDR = status.lanCIDR else {
            return []
        }

        let path = routedClientsCachePath()
        guard let attributes = try? fileManager.attributesOfItem(atPath: path),
              let modified = attributes[.modificationDate] as? Date,
              now.timeIntervalSince(modified) <= 15,
              let content = try? String(contentsOfFile: path) else {
            return nil
        }

        return Set(Self.parseRoutedClientIPs(output: content, lanCIDR: lanCIDR))
    }

    func blockedClientsPath() -> String {
        URL(fileURLWithPath: gatewayPath)
            .appendingPathComponent("blocked_clients.txt")
            .path
    }

    func blockedIPs() -> Set<String> {
        let path = blockedClientsPath()
        guard let content = try? String(contentsOfFile: path) else {
            return []
        }

        return Set(content
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") })
    }

    func setDevice(_ ipAddress: String, allowed: Bool) throws -> CommandResult {
        guard Self.isValidIPv4(ipAddress) else {
            throw GatewayValidationError.invalidIPAddress(ipAddress)
        }

        try validate(script: .start)
        let file = PrivilegedCommandRunner.shellQuoted(blockedClientsPath())
        let ip = PrivilegedCommandRunner.shellQuoted(ipAddress)
        let start = PrivilegedCommandRunner.shellQuoted(scriptPath(.start))
        let mode = allowed ? "allow" : "block"
        let command = """
        file=\(file); ip=\(ip); mode=\(mode); tmp="$file.tmp.$$"; /bin/mkdir -p "$(/usr/bin/dirname "$file")"; /usr/bin/touch "$file"; /usr/bin/grep -vxF "$ip" "$file" > "$tmp" || true; if [ "$mode" = block ]; then /bin/echo "$ip" >> "$tmp"; fi; /usr/bin/sort -u "$tmp" > "$file"; /bin/rm -f "$tmp"; /bin/sh \(start)
        """
        return try privilegedRunner.runShellCommandAsAdministrator(command)
    }

    static func isValidIPv4(_ ipAddress: String) -> Bool {
        let parts = ipAddress.components(separatedBy: ".")
        guard parts.count == 4 else {
            return false
        }
        return parts.allSatisfy { part in
            guard let value = Int(part), String(value) == part else {
                return false
            }
            return value >= 0 && value <= 255
        }
    }

    func defaultHomeGateway(for status: GatewayStatus) -> String? {
        guard let result = try? commandRunner.run("/usr/sbin/netstat", arguments: ["-rn", "-f", "inet"]), result.succeeded else {
            return nil
        }
        return Self.parseDefaultHomeGateway(output: result.combinedOutput, lanInterface: status.lanInterface, lanCIDR: status.lanCIDR)
    }

    static func parseDefaultHomeGateway(output: String, lanInterface: String?, lanCIDR: String?) -> String? {
        let prefix = lanCIDR.map(ipv4Prefix(from:)) ?? ""
        let lines = output.components(separatedBy: .newlines)

        for line in lines {
            let parts = line.split { $0 == " " || $0 == "\t" }.map(String.init)
            guard parts.count >= 4, parts[0] == "default" else {
                continue
            }
            let gateway = parts[1]
            let interface = parts[3]
            guard interface == lanInterface, isValidIPv4(gateway) else {
                continue
            }
            return gateway
        }

        for line in lines {
            let parts = line.split { $0 == " " || $0 == "\t" }.map(String.init)
            guard let first = parts.first, isValidIPv4(first) else {
                continue
            }
            if prefix.isEmpty || first.hasPrefix(prefix) {
                return first
            }
        }

        return nil
    }

    func trafficSnapshot(for status: GatewayStatus) -> TrafficSnapshot {
        let interfaces = [status.lanInterface, status.vpnInterface].compactMap { $0 }
        guard !interfaces.isEmpty else {
            return .empty
        }

        guard let result = try? commandRunner.run("/usr/sbin/netstat", arguments: ["-ibn"]), result.succeeded else {
            return .empty
        }

        return Self.parseTrafficSnapshot(output: result.combinedOutput, interfaceNames: interfaces)
    }

    static func parseTrafficSnapshot(output: String, interfaceNames: [String]) -> TrafficSnapshot {
        let wanted = Set(interfaceNames)
        var inbound: Int64 = 0
        var outbound: Int64 = 0

        for line in output.components(separatedBy: .newlines) {
            let parts = line.split { $0 == " " || $0 == "\t" }.map(String.init)
            guard let name = parts.first, wanted.contains(name) else {
                continue
            }

            let numbers = parts.compactMap(Int64.init)
            guard numbers.count >= 7 else {
                continue
            }

            inbound += numbers[numbers.count - 5]
            outbound += numbers[numbers.count - 2]
        }

        return TrafficSnapshot(inboundBytes: inbound, outboundBytes: outbound)
    }

    func runPrivileged(_ script: GatewayScript) throws -> CommandResult {
        try validate(script: script)
        let command = "/bin/sh \(PrivilegedCommandRunner.shellQuoted(scriptPath(script)))"
        return try privilegedRunner.runShellCommandAsAdministrator(command)
    }
}

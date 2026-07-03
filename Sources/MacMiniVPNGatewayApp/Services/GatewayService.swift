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

    func runPrivileged(_ script: GatewayScript) throws -> CommandResult {
        try validate(script: script)
        let command = "/bin/sh \(PrivilegedCommandRunner.shellQuoted(scriptPath(script)))"
        return try privilegedRunner.runShellCommandAsAdministrator(command)
    }
}

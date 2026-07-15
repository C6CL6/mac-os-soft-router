import CryptoKit
import Foundation
import LicenseCore
import LicenseIssuerCore

enum CommandError: LocalizedError {
    case usage(String)
    case keyAlreadyExists
    case keyMissing
    case unknownPlan(String)

    var errorDescription: String? {
        switch self {
        case .usage(let message): return message
        case .keyAlreadyExists: return "签发私钥已经存在于登录钥匙串，拒绝覆盖。"
        case .keyMissing: return "登录钥匙串中没有签发私钥，请先运行 setup。"
        case .unknownPlan(let value): return "未知套餐：\(value)。可用值：ten、month、quarter、year。"
        }
    }
}

@main
enum LicenseIssuerCommand {
    static func main() {
        do {
            try run(Array(CommandLine.arguments.dropFirst()))
        } catch {
            FileHandle.standardError.write(Data("错误：\(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    private static func run(_ arguments: [String]) throws {
        guard let command = arguments.first else { throw CommandError.usage(usage) }
        switch command {
        case "setup": try setup(arguments)
        case "issue": try issue(arguments)
        case "verify": try verify(arguments)
        case "restore": try restore(arguments)
        case "status": try status()
        case "help", "--help", "-h": print(usage)
        default: throw CommandError.usage(usage)
        }
    }

    private static func setup(_ arguments: [String]) throws {
        let backupPath = try option("--backup", in: arguments)
        let sourcePath = try option("--public-key-source", in: arguments)
        let store = IssuerKeyStore()
        guard try store.load() == nil else { throw CommandError.keyAlreadyExists }

        let privateKey = P256.Signing.PrivateKey()
        let backup = try IssuerKeyBackup.create(privateKey: privateKey)
        let backupURL = URL(fileURLWithPath: backupPath)
        try FileManager.default.createDirectory(at: backupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try backup.data.write(to: backupURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backupURL.path)

        let publicKeyBase64 = privateKey.publicKey.x963Representation.base64EncodedString()
        let source = """
        import CryptoKit
        import Foundation

        enum LicensePublicKey {
            private static let x963Base64 = "\(publicKeyBase64)"

            static let publicKey = try! P256.Signing.PublicKey(
                x963Representation: Data(base64Encoded: x963Base64)!
            )
        }
        """
        let sourceURL = URL(fileURLWithPath: sourcePath)
        try Data((source + "\n").utf8).write(to: sourceURL, options: .atomic)
        try store.save(privateKey)

        print("签发私钥已保存到登录钥匙串。")
        print("加密备份：\(backupURL.path)")
        print("公钥源码：\(sourceURL.path)")
        print("\n恢复码只显示这一次，请保存到密码管理器或纸质保险位置：")
        print(backup.recoveryCode)
    }

    private static func issue(_ arguments: [String]) throws {
        let planValue = try option("--plan", in: arguments).lowercased()
        guard let plan = LicensePlan(rawValue: planValue) else { throw CommandError.unknownPlan(planValue) }
        let request = try option("--request", in: arguments)
        let store = IssuerKeyStore()
        guard let privateKey = try store.load() else { throw CommandError.keyMissing }
        let requestPayload = try LicenseCodec.decodeRequest(request)
        let ledger = IssuerLedgerStore()
        let priorRecord = try ledger.load(machineCode: requestPayload.machineCode)
        let now = Date()
        let result = try LicenseIssuance.issue(
            plan: plan,
            requestCode: request,
            now: now,
            privateKey: privateKey,
            priorRecord: priorRecord
        )
        try ledger.save(
            IssuerLedgerRecord(
                machineCode: result.payload.machineCode,
                latestExpiry: result.payload.expiresAt,
                firstIssuedAt: priorRecord?.firstIssuedAt ?? Int64(now.timeIntervalSince1970)
            )
        )
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd"

        print("套餐：\(plan.localizedName)（\(plan.priceText)）")
        print("机器码：\(result.payload.machineCode)")
        print("剩余试用补足：\(result.trialBonusDays) 天")
        print("本次授权总天数：\(result.totalDays) 天")
        print("到期日：\(formatter.string(from: Date(timeIntervalSince1970: TimeInterval(result.payload.expiresAt))))")
        print("授权码：")
        print(result.licenseKey)
    }

    private static func restore(_ arguments: [String]) throws {
        let backupPath = try option("--backup", in: arguments)
        print("请输入恢复码：", terminator: "")
        guard let recoveryCode = readLine()?.trimmingCharacters(in: .whitespacesAndNewlines), !recoveryCode.isEmpty else {
            throw CommandError.usage("恢复码不能为空。")
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: backupPath))
        let privateKey = try IssuerKeyBackup.restore(data: data, recoveryCode: recoveryCode)
        try IssuerKeyStore().save(privateKey)
        print("签发私钥已恢复到登录钥匙串。")
    }

    private static func verify(_ arguments: [String]) throws {
        let license = try option("--license", in: arguments)
        let expectedMachine = try option("--machine", in: arguments)
        let store = IssuerKeyStore()
        guard let privateKey = try store.load() else { throw CommandError.keyMissing }
        let payload = try LicenseCodec.verify(license, publicKey: privateKey.publicKey)
        guard payload.machineCode == expectedMachine else {
            throw CommandError.usage("授权码机器码与预期机器码不一致。")
        }

        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd"
        print("验证结果：签名有效，机器码匹配")
        print("套餐：\(payload.plan.localizedName)")
        print("到期日：\(formatter.string(from: Date(timeIntervalSince1970: TimeInterval(payload.expiresAt))))")
    }

    private static func status() throws {
        guard let key = try IssuerKeyStore().load() else { throw CommandError.keyMissing }
        print("签发私钥：已安装")
        print("公钥：\(key.publicKey.x963Representation.base64EncodedString())")
    }

    private static func option(_ name: String, in arguments: [String]) throws -> String {
        guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else {
            throw CommandError.usage("缺少参数 \(name)。\n\n\(usage)")
        }
        return arguments[index + 1]
    }

    private static let usage = """
    用法：
      LicenseIssuer setup --backup <备份路径> --public-key-source <公钥源码路径>
      LicenseIssuer issue --plan <ten|month|quarter|year> --request <授权申请码>
      LicenseIssuer verify --license <授权码> --machine <机器码>
      LicenseIssuer restore --backup <备份路径>
      LicenseIssuer status
    """
}

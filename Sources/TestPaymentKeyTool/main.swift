import Foundation
import TestPaymentCore

@main
enum TestPaymentKeyToolCommand {
    static func main() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard arguments == ["setup"] else {
            FileHandle.standardError.write(Data("用法：TestPaymentKeyTool setup\n".utf8))
            exit(2)
        }

        let repositoryRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let paths = TestPaymentPaths(root: repositoryRoot.appending(path: ".local-test-payment"))
        let sourceURL = repositoryRoot
            .appending(path: "Sources/MacMiniVPNGatewayApp/Configuration/TestLicensePublicKey.swift")
        try TestSigningIdentity.setup(
            backupURL: paths.privateKeyBackup,
            recoveryCodeURL: paths.recoveryCode,
            publicKeySourceURL: sourceURL
        )
        print("独立测试签名私钥已保存到登录钥匙串。")
        print("测试密钥加密备份：\(paths.privateKeyBackup.path)")
        print("测试恢复码已保存到：\(paths.recoveryCode.path)")
        print("测试公钥源码：\(sourceURL.path)")
    }
}

import Foundation
import LicenseIssuerCore
import TestPaymentCore

var retainedServer: HTTPServer?

do {
    let repositoryRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let paths = TestPaymentPaths(root: repositoryRoot.appending(path: ".local-test-payment"))
    let backupData = try Data(contentsOf: paths.privateKeyBackup)
    let recoveryCode = try String(contentsOf: paths.recoveryCode, encoding: .utf8)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let privateKey = try IssuerKeyBackup.restore(data: backupData, recoveryCode: recoveryCode)
    let service = try TestPaymentService(
        store: JSONTestPaymentStore(fileURL: paths.state),
        privateKey: privateKey,
        baseURL: URL(string: "http://127.0.0.1:8787")!
    )
    retainedServer = try HTTPServer(router: RequestRouter(service: service))
    retainedServer?.start()
    dispatchMain()
} catch {
    FileHandle.standardError.write(Data("无法启动测试支付服务：\(error.localizedDescription)\n".utf8))
    exit(1)
}

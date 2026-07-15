import Foundation

public struct TestPaymentPaths {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public var state: URL { root.appending(path: "orders.json") }
    public var ledger: URL { root.appending(path: "issuance-ledger.json") }
    public var log: URL { root.appending(path: "server.log") }
    public var privateKeyBackup: URL { root.appending(path: "test-license-private.backup") }
    public var recoveryCode: URL { root.appending(path: "test-license-recovery.txt") }
}

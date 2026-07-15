import Foundation
import LicenseCore
import LicenseIssuerCore

public struct TestPaymentSnapshot: Codable, Equatable {
    public var orders: [PaymentOrder]
    public var ledger: [String: IssuerLedgerRecord]

    public init(orders: [PaymentOrder] = [], ledger: [String: IssuerLedgerRecord] = [:]) {
        self.orders = orders
        self.ledger = ledger
    }
}

public protocol TestPaymentStore: AnyObject {
    func load() throws -> TestPaymentSnapshot
    func save(_ snapshot: TestPaymentSnapshot) throws
}

public final class InMemoryTestPaymentStore: TestPaymentStore {
    private var snapshot: TestPaymentSnapshot

    public init(snapshot: TestPaymentSnapshot = TestPaymentSnapshot()) {
        self.snapshot = snapshot
    }

    public func load() throws -> TestPaymentSnapshot { snapshot }
    public func save(_ snapshot: TestPaymentSnapshot) throws { self.snapshot = snapshot }
}

public final class JSONTestPaymentStore: TestPaymentStore {
    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func load() throws -> TestPaymentSnapshot {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return TestPaymentSnapshot() }
        return try JSONDecoder().decode(TestPaymentSnapshot.self, from: Data(contentsOf: fileURL))
    }

    public func save(_ snapshot: TestPaymentSnapshot) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(snapshot).write(to: fileURL, options: .atomic)
    }
}

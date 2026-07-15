import CryptoKit
import XCTest
@testable import LicenseCore
@testable import LicenseIssuerCore
@testable import TestPaymentCore

final class TestPaymentServiceTests: XCTestCase {
    private let machineCode = "MOSR-MAC-AAAA-BBBB-CCCC-DDDD-EEEE-FFFF"
    private let now = Date(timeIntervalSince1970: 1_768_348_800) // 2026-01-14 UTC

    func testCreateOrderUsesServerPlanAndIsIdempotent() async throws {
        let harness = try makeHarness()
        let request = try createRequest(plan: .quarter, clientRequestID: "request-1")

        let first = try await harness.service.createOrder(request)
        let second = try await harness.service.createOrder(request)

        XCTAssertEqual(first.orderID, "order-1")
        XCTAssertEqual(second.orderID, first.orderID)
        XCTAssertEqual(first.planName, "90 天")
        XCTAssertEqual(first.priceText, "19.8 元")
        XCTAssertEqual(first.status, .pending)
    }

    func testMarkPaidSignsOnceAndRepeatedCallbackIsIdempotent() async throws {
        let harness = try makeHarness()
        let created = try await harness.service.createOrder(try createRequest(plan: .month, clientRequestID: "request-2"))

        let first = try await harness.service.markPaid(orderID: created.orderID)
        let second = try await harness.service.markPaid(orderID: created.orderID)

        XCTAssertEqual(first.status, .licensed)
        XCTAssertEqual(second.licenseKey, first.licenseKey)
        let key = try XCTUnwrap(first.licenseKey)
        let payload = try LicenseCodec.verify(key, publicKey: harness.privateKey.publicKey)
        XCTAssertEqual(payload.machineCode, machineCode)
        XCTAssertEqual(payload.plan, .month)
    }

    func testFailedCancelledAndExpiredOrdersDoNotIssueLicense() async throws {
        var currentNow = now
        let harness = try makeHarness(clock: { currentNow })
        let failed = try await harness.service.createOrder(try createRequest(plan: .ten, clientRequestID: "failed"))
        let cancelled = try await harness.service.createOrder(try createRequest(plan: .ten, clientRequestID: "cancelled"))
        let expired = try await harness.service.createOrder(try createRequest(plan: .ten, clientRequestID: "expired"))

        let failedStatus = try await harness.service.markFailed(orderID: failed.orderID)
        let cancelledStatus = try await harness.service.cancel(orderID: cancelled.orderID)
        XCTAssertEqual(failedStatus.status, .failed)
        XCTAssertEqual(cancelledStatus.status, .cancelled)
        currentNow = now.addingTimeInterval(601)
        let expiredStatus = try await harness.service.status(orderID: expired.orderID)

        XCTAssertEqual(expiredStatus.status, .expired)
        XCTAssertNil(expiredStatus.licenseKey)
        await XCTAssertThrowsErrorAsync { _ = try await harness.service.markPaid(orderID: failed.orderID) }
        await XCTAssertThrowsErrorAsync { _ = try await harness.service.markPaid(orderID: cancelled.orderID) }
        await XCTAssertThrowsErrorAsync { _ = try await harness.service.markPaid(orderID: expired.orderID) }
    }

    func testSecondOrderForMachineDoesNotRepeatTrialBonus() async throws {
        let harness = try makeHarness()
        let firstOrder = try await harness.service.createOrder(try createRequest(plan: .quarter, clientRequestID: "first"))
        let first = try await harness.service.markPaid(orderID: firstOrder.orderID)
        let secondOrder = try await harness.service.createOrder(try createRequest(plan: .month, clientRequestID: "second"))
        let second = try await harness.service.markPaid(orderID: secondOrder.orderID)

        let firstPayload = try LicenseCodec.verify(try XCTUnwrap(first.licenseKey), publicKey: harness.privateKey.publicKey)
        let secondPayload = try LicenseCodec.verify(try XCTUnwrap(second.licenseKey), publicKey: harness.privateKey.publicKey)
        let extensionSeconds = secondPayload.expiresAt - firstPayload.expiresAt
        XCTAssertEqual(extensionSeconds, 30 * 86_400)
    }

    private func makeHarness(clock: @escaping () -> Date = { Date(timeIntervalSince1970: 1_768_348_800) }) throws -> Harness {
        let privateKey = P256.Signing.PrivateKey()
        var nextID = 0
        let service = try TestPaymentService(
            store: InMemoryTestPaymentStore(),
            privateKey: privateKey,
            baseURL: URL(string: "http://127.0.0.1:8787")!,
            clock: clock,
            idGenerator: {
                nextID += 1
                return "order-\(nextID)"
            }
        )
        return Harness(service: service, privateKey: privateKey)
    }

    private func createRequest(plan: LicensePlan, clientRequestID: String) throws -> CreatePaymentOrderRequest {
        let authorizationRequest = try LicenseCodec.encodeRequest(
            LicenseRequestPayload(
                machineCode: machineCode,
                requestedAt: Int64(now.timeIntervalSince1970),
                trialStartAt: Int64(now.addingTimeInterval(-2 * 86_400).timeIntervalSince1970),
                trialDaysUsed: 2,
                trialDaysRemaining: 13,
                currentLicense: nil
            )
        )
        return CreatePaymentOrderRequest(
            authorizationRequest: authorizationRequest,
            plan: plan,
            appVersion: "1.1.0-test",
            clientRequestID: clientRequestID
        )
    }
}

private struct Harness {
    let service: TestPaymentService
    let privateKey: P256.Signing.PrivateKey
}

private func XCTAssertThrowsErrorAsync(
    _ expression: () async throws -> Void,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    do {
        try await expression()
        XCTFail("Expected error", file: file, line: line)
    } catch {}
}

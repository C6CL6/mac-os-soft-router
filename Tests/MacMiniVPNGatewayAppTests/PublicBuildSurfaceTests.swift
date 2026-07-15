import Foundation
import XCTest

final class PublicBuildSurfaceTests: XCTestCase {
    func testBillingOverrideControlsAreInternalBuildOnly() throws {
        let licenseView = try source("Sources/MacMiniVPNGatewayApp/Views/LicenseView.swift")
        let settingsView = try source("Sources/MacMiniVPNGatewayApp/Views/SettingsView.swift")

        XCTAssertTrue(licenseView.contains("#if INTERNAL_BUILD && !ALIPAY_SANDBOX_PAYMENT\n            adminPanel\n            #endif"))
        XCTAssertTrue(licenseView.contains("#if INTERNAL_BUILD && !ALIPAY_SANDBOX_PAYMENT\n    private var adminPanel"))
        XCTAssertTrue(settingsView.contains("#if INTERNAL_BUILD && !ALIPAY_SANDBOX_PAYMENT\n            Section(\"授权与收费\")"))
    }

    func testLicenseViewExposesMachineBoundRequestWorkflow() throws {
        let licenseView = try source("Sources/MacMiniVPNGatewayApp/Views/LicenseView.swift")

        XCTAssertTrue(licenseView.contains("复制机器码"))
        XCTAssertTrue(licenseView.contains("复制授权申请码"))
        XCTAssertTrue(licenseView.contains("已使用试用"))
        XCTAssertTrue(licenseView.contains("剩余试用"))
    }

    func testTestPaymentControlsAreCompilerGated() throws {
        let licenseView = try source("Sources/MacMiniVPNGatewayApp/Views/LicenseView.swift")
        let publicKey = try source("Sources/MacMiniVPNGatewayApp/Configuration/LicensePublicKey.swift")
        let licenseService = try source("Sources/MacMiniVPNGatewayApp/Services/LicenseService.swift")

        XCTAssertTrue(licenseView.contains("#if TEST_PAYMENT"))
        XCTAssertTrue(licenseView.contains("打开测试收银台"))
        XCTAssertTrue(publicKey.contains("#if TEST_PAYMENT"))
        XCTAssertTrue(publicKey.contains("TestLicensePublicKey.publicKey"))
        XCTAssertTrue(licenseService.contains("com.a-tube.mac-mini-vpn-gateway.license.test-payment"))
        XCTAssertTrue(licenseService.contains("#if TEST_PAYMENT"))
    }

    func testTestPaymentBuildHidesManualLicenseWorkflowUnderAdvancedSupport() throws {
        let licenseView = try source("Sources/MacMiniVPNGatewayApp/Views/LicenseView.swift")

        XCTAssertTrue(licenseView.contains("DisclosureGroup(\"高级支持\""))
        XCTAssertTrue(licenseView.contains("advancedSupportPanel\n            #else\n            machineLicensePanel\n            activationPanel\n            #endif"))
        XCTAssertTrue(licenseView.contains("默认不需要复制申请码或手动输入授权码"))
    }

    func testAlipaySandboxBuildDoesNotExposeManualAuthorizationPanels() throws {
        let licenseView = try source("Sources/MacMiniVPNGatewayApp/Views/LicenseView.swift")
        let settingsView = try source("Sources/MacMiniVPNGatewayApp/Views/SettingsView.swift")

        XCTAssertTrue(licenseView.contains("#if ALIPAY_SANDBOX_PAYMENT\n            EmptyView()\n            #elseif TEST_PAYMENT"))
        XCTAssertTrue(licenseView.contains("#if INTERNAL_BUILD && !ALIPAY_SANDBOX_PAYMENT\n            adminPanel"))
        XCTAssertTrue(settingsView.contains("#if INTERNAL_BUILD && !ALIPAY_SANDBOX_PAYMENT\n            Section(\"授权与收费\")"))
    }

    private func source(_ relativePath: String) throws -> String {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: repositoryRoot.appendingPathComponent(relativePath), encoding: .utf8)
    }
}

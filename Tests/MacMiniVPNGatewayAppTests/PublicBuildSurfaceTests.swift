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
        XCTAssertTrue(licenseService.contains("#elseif TEST_PAYMENT"))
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

        XCTAssertTrue(licenseView.contains("#if ALIPAY_SANDBOX_PAYMENT\n            if let store = licenseStore.alipaySandboxPaymentStore"))
        XCTAssertTrue(licenseView.contains("#elseif TEST_PAYMENT"))
        XCTAssertTrue(licenseView.contains("#if INTERNAL_BUILD && !ALIPAY_SANDBOX_PAYMENT\n            adminPanel"))
        XCTAssertTrue(settingsView.contains("#if INTERNAL_BUILD && !ALIPAY_SANDBOX_PAYMENT\n            Section(\"授权与收费\")"))
    }

    func testAlipaySandboxBuildIsIsolatedAndHasNoPrivatePaymentSecrets() throws {
        let licenseView = try source("Sources/MacMiniVPNGatewayApp/Views/LicenseView.swift")
        let licenseStore = try source("Sources/MacMiniVPNGatewayApp/Stores/LicenseStore.swift")
        let licenseService = try source("Sources/MacMiniVPNGatewayApp/Services/LicenseService.swift")
        let sandboxPublicKey = try source("Sources/MacMiniVPNGatewayApp/Configuration/SandboxCloudLicensePublicKey.swift")
        let paymentConfiguration = try source("Sources/MacMiniVPNGatewayApp/Configuration/PaymentServiceConfiguration.swift")
        let buildScript = try source("script/build_and_run_alipay_sandbox.sh")

        XCTAssertTrue(licenseView.contains("支付宝沙箱"))
        XCTAssertTrue(licenseView.contains("不会产生真实扣款"))
        XCTAssertTrue(licenseView.contains("#if ALIPAY_SANDBOX_PAYMENT"))
        XCTAssertTrue(licenseStore.contains("#if ALIPAY_SANDBOX_PAYMENT"))
        XCTAssertTrue(licenseService.contains("#if ALIPAY_SANDBOX_PAYMENT"))
        XCTAssertTrue(licenseService.contains("com.a-tube.mac-mini-vpn-gateway.license.alipay-sandbox"))
        XCTAssertTrue(licenseService.contains("SandboxCloudLicensePublicKey.publicKey"))
        XCTAssertTrue(sandboxPublicKey.contains("Dedicated sandbox cloud signing public key"))
        XCTAssertFalse(sandboxPublicKey.contains("interoperability-fixture"))
        XCTAssertTrue(sandboxPublicKey.contains("publicKey"))
        XCTAssertTrue(paymentConfiguration.contains("VPNPaymentServiceBaseURL"))
        XCTAssertTrue(paymentConfiguration.contains("https"))
        XCTAssertTrue(paymentConfiguration.contains("配置"))
        XCTAssertTrue(buildScript.contains("PAYMENT_SERVICE_BASE_URL"))
        XCTAssertTrue(buildScript.contains("https://"))
        XCTAssertTrue(buildScript.contains("-DALIPAY_SANDBOX_PAYMENT"))
        XCTAssertTrue(buildScript.contains("Mac OS软路由-支付宝沙箱.app"))
        XCTAssertTrue(buildScript.contains("codesign"))
        XCTAssertTrue(buildScript.contains("forbidden_markers"))

        let appSources = [licenseView, licenseStore, licenseService, sandboxPublicKey, paymentConfiguration].joined(separator: "\n")
        for forbiddenMarker in ["ALIPAY_SANDBOX_APP_PRIVATE_KEY", "SUPABASE_SERVICE_ROLE_KEY", "ALIPAY_SANDBOX_LICENSE_PRIVATE_KEY"] {
            XCTAssertFalse(appSources.contains(forbiddenMarker), "App source must not contain \\(forbiddenMarker)")
        }
    }

    private func source(_ relativePath: String) throws -> String {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: repositoryRoot.appendingPathComponent(relativePath), encoding: .utf8)
    }
}

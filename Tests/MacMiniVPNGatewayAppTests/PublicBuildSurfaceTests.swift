import Foundation
import XCTest

final class PublicBuildSurfaceTests: XCTestCase {
    func testBillingOverrideControlsAreInternalBuildOnly() throws {
        let licenseView = try source("Sources/MacMiniVPNGatewayApp/Views/LicenseView.swift")
        let settingsView = try source("Sources/MacMiniVPNGatewayApp/Views/SettingsView.swift")

        XCTAssertTrue(licenseView.contains("#if INTERNAL_BUILD\n            adminPanel\n            #endif"))
        XCTAssertTrue(licenseView.contains("#if INTERNAL_BUILD\n    private var adminPanel"))
        XCTAssertTrue(settingsView.contains("#if INTERNAL_BUILD\n            Section(\"授权与收费\")"))
    }

    private func source(_ relativePath: String) throws -> String {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: repositoryRoot.appendingPathComponent(relativePath), encoding: .utf8)
    }
}

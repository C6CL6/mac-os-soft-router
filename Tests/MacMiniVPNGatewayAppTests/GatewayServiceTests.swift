import XCTest
@testable import MacMiniVPNGatewayApp

final class GatewayServiceTests: XCTestCase {
    func testDefaultGatewayPathResolvesToAnExistingRuntimeDirectory() {
        let path = GatewayService.defaultGatewayPath()
        XCTAssertEqual(
            FileManager.default.fileExists(atPath: path),
            true
        )
    }

    func testInstalledGatewayPathUsesSystemApplicationSupport() {
        XCTAssertEqual(
            GatewayService.installedGatewayPath,
            "/Library/Application Support/Mac Mini VPN Gateway/runtime"
        )
    }

    func testLocalGatewayPathUsesCurrentRuntimeDirectory() {
        XCTAssertEqual(
            GatewayService.localGatewayPath,
            "/Volumes/长城/codex练习/mac-mini-anycast-gateway"
        )
    }

    func testScriptPathBuildsExpectedBinPath() {
        let service = GatewayService(gatewayPath: "/tmp/gateway")
        XCTAssertEqual(service.scriptPath(.status), "/tmp/gateway/bin/status.sh")
        XCTAssertEqual(service.scriptPath(.installLaunchd), "/tmp/gateway/bin/install-launchd.sh")
    }

    func testValidationFailsForMissingGatewayDirectory() {
        let service = GatewayService(gatewayPath: "/tmp/not-a-real-gateway-\(UUID().uuidString)")
        XCTAssertThrowsError(try service.validate(script: .status)) { error in
            XCTAssertEqual(
                error as? GatewayValidationError,
                .missingGatewayDirectory(service.gatewayPath)
            )
        }
    }

    func testStatusParserExtractsCoreFields() {
        let output = """
        == Config ==
        LAN interface: en0
        LAN IP:        192.168.2.66
        LAN CIDR:      192.168.2.0/24
        PF anchor:     com.a-tube/vpn-gateway

        == VPN route for 8.8.8.8 ==
           interface: utun6

        == IPv4 forwarding ==
        net.inet.ip.forwarding: 1

        == Recent log ==
        2026-07-03 10:00:00 Gateway active
        """

        let status = GatewayStatus(rawOutput: output)
        XCTAssertEqual(status.lanInterface, "en0")
        XCTAssertEqual(status.lanIP, "192.168.2.66")
        XCTAssertEqual(status.lanCIDR, "192.168.2.0/24")
        XCTAssertEqual(status.pfAnchor, "com.a-tube/vpn-gateway")
        XCTAssertEqual(status.vpnInterface, "utun6")
        XCTAssertEqual(status.ipv4Forwarding, "1")
        XCTAssertEqual(status.recentLog, "2026-07-03 10:00:00 Gateway active")
    }
}

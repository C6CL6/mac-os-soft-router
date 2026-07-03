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

    func testStatusHealthIsActiveWhenCoreChecksPass() {
        let status = GatewayStatus(rawOutput: """
        == Config ==
        LAN interface: en0
        LAN IP:        192.168.2.66

        == VPN route for 8.8.8.8 ==
           interface: utun4

        == IPv4 forwarding ==
        net.inet.ip.forwarding: 1
        """)

        XCTAssertEqual(status.health, .active)
        XCTAssertEqual(status.health.localizedTitle, "运行中")
    }

    func testStatusHealthIsPartialWhenOnlySomeChecksPass() {
        let status = GatewayStatus(rawOutput: """
        == Config ==
        LAN interface: en0
        LAN IP:        192.168.2.66

        == IPv4 forwarding ==
        net.inet.ip.forwarding: 0
        """)

        XCTAssertEqual(status.health, .partial)
        XCTAssertEqual(status.health.localizedTitle, "部分就绪")
    }

    func testStatusHealthIsInactiveWhenNoCoreChecksPass() {
        let status = GatewayStatus(rawOutput: "")

        XCTAssertEqual(status.health, .inactive)
        XCTAssertEqual(status.health.localizedTitle, "未运行")
    }


    func testParseARPDevicesExtractsLanDevices() {
        let output = """
        ? (192.168.2.1) at aa:bb:cc:dd:ee:ff on en0 ifscope [ethernet]
        ? (192.168.2.88) at 11:22:33:44:55:66 on en0 ifscope [ethernet]
        ? (10.0.0.2) at 77:88:99:aa:bb:cc on en0 ifscope [ethernet]
        """

        let devices = GatewayService.parseARPDevices(output: output, lanCIDR: "192.168.2.0/24", now: Date(timeIntervalSince1970: 1000))

        XCTAssertEqual(devices.map(\.ipAddress), ["192.168.2.1", "192.168.2.88"])
        XCTAssertEqual(devices.first?.macAddress, "aa:bb:cc:dd:ee:ff")
    }


    func testParseTrafficSnapshotExtractsInterfaceBytes() {
        let output = """
        Name       Mtu   Network       Address            Ipkts Ierrs     Ibytes    Opkts Oerrs     Obytes  Coll
        en0        1500  <Link#7>      aa:bb:cc:dd:ee:ff 100   0         2048      200   0         4096    0
        utun4      1380  <Link#22>                         10   0         1024       20   0         3072    0
        """

        let snapshot = GatewayService.parseTrafficSnapshot(output: output, interfaceNames: ["en0", "utun4"])

        XCTAssertEqual(snapshot.inboundBytes, 3072)
        XCTAssertEqual(snapshot.outboundBytes, 7168)
    }

}

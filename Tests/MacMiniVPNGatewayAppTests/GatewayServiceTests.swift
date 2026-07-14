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


    func testParseARPDevicesDeduplicatesByIPAddress() {
        let output = """
        ? (192.168.2.88) at 11:22:33:44:55:66 on en0 ifscope [ethernet]
        ? (192.168.2.88) at 11:22:33:44:55:66 on en0 ifscope [ethernet]
        """

        let devices = GatewayService.parseARPDevices(output: output, lanCIDR: "192.168.2.0/24", now: Date(timeIntervalSince1970: 1000))

        XCTAssertEqual(devices.map(\.ipAddress), ["192.168.2.88"])
    }

    func testParseRoutedClientIPsExtractsLanIPsFromPFState() {
        let output = """
        all tcp 172.16.0.2:62000 (192.168.2.88:62000) -> 8.8.8.8:443 ESTABLISHED:ESTABLISHED
        all udp 172.16.0.2:53000 (192.168.2.91:53000) -> 1.1.1.1:53 MULTIPLE:SINGLE
        all tcp 10.0.0.2:1111 -> 8.8.4.4:443 ESTABLISHED:ESTABLISHED
        """

        let routed = GatewayService.parseRoutedClientIPs(output: output, lanCIDR: "192.168.2.0/24")

        XCTAssertEqual(routed, ["192.168.2.88", "192.168.2.91"])
    }

    func testCachedRoutedClientIPsReadsFreshPFStateCache() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("gateway-cache-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let cache = directory.appendingPathComponent("routed_clients.state")
        try """
        all tcp 172.16.0.2:62000 (192.168.2.88:62000) -> 8.8.8.8:443 ESTABLISHED:ESTABLISHED
        all udp 172.16.0.2:53000 (192.168.2.91:53000) -> 1.1.1.1:53 MULTIPLE:SINGLE
        """.write(to: cache, atomically: true, encoding: .utf8)

        let service = GatewayService(gatewayPath: directory.path)
        let status = GatewayStatus(rawOutput: """
        LAN CIDR:      192.168.2.0/24
        PF anchor:     com.apple/vpn-gateway
        """)

        XCTAssertEqual(service.cachedRoutedClientIPs(for: status), ["192.168.2.88", "192.168.2.91"])
    }

    func testTrafficSnapshotSubtractsBaselineWithoutNegativeValues() {
        let current = TrafficSnapshot(inboundBytes: 12_000, outboundBytes: 4_000)
        let baseline = TrafficSnapshot(inboundBytes: 10_000, outboundBytes: 5_000)

        let delta = current.subtracting(baseline)

        XCTAssertEqual(delta.inboundBytes, 2_000)
        XCTAssertEqual(delta.outboundBytes, 0)
    }

    func testRoutedClientIPsIfAvailableReturnsNilWhenPFStateCannotBeReadWithoutPrompt() {
        struct DeniedPFRunner: CommandRunning {
            func run(_ executable: String, arguments: [String]) throws -> CommandResult {
                CommandResult(exitCode: 1, output: "", errorOutput: "pfctl: /dev/pf: Permission denied")
            }
        }

        let service = GatewayService(gatewayPath: "/tmp/gateway", commandRunner: DeniedPFRunner())
        let status = GatewayStatus(rawOutput: """
        LAN CIDR:      192.168.2.0/24
        PF anchor:     com.apple/vpn-gateway
        """)

        XCTAssertNil(service.routedClientIPsIfAvailable(for: status, allowAdministratorPrompt: false))
    }

    func testRoutedClientIPsFallsBackToPrivilegedPFStateWhenPermissionDenied() {
        struct DeniedPFRunner: CommandRunning {
            func run(_ executable: String, arguments: [String]) throws -> CommandResult {
                CommandResult(exitCode: 1, output: "", errorOutput: "pfctl: /dev/pf: Permission denied")
            }
        }

        struct PrivilegedPFRunner: PrivilegedCommandRunning {
            func runShellCommandAsAdministrator(_ command: String) throws -> CommandResult {
                XCTAssertTrue(command.contains("/sbin/pfctl"))
                return CommandResult(
                    exitCode: 0,
                    output: "all tcp 172.16.0.2:62000 (192.168.2.88:62000) -> 8.8.8.8:443 ESTABLISHED:ESTABLISHED",
                    errorOutput: ""
                )
            }
        }

        let service = GatewayService(
            gatewayPath: "/tmp/gateway",
            commandRunner: DeniedPFRunner(),
            privilegedRunner: PrivilegedPFRunner()
        )
        let status = GatewayStatus(rawOutput: """
        LAN CIDR:      192.168.2.0/24
        PF anchor:     com.apple/vpn-gateway
        """)

        XCTAssertEqual(service.routedClientIPs(for: status, allowAdministratorPrompt: true), ["192.168.2.88"])
    }


    func testDeviceNoteUsesMACWhenAvailable() {
        let device = GatewayDevice(
            id: "192.168.2.88",
            ipAddress: "192.168.2.88",
            macAddress: "AA:BB:CC:DD:EE:FF",
            firstSeen: Date(timeIntervalSince1970: 1),
            lastSeen: Date(timeIntervalSince1970: 1)
        )
        var notes: [String: String] = [:]

        DeviceNotes.set("Apple TV", for: device, in: &notes)

        XCTAssertEqual(notes, ["mac:aa:bb:cc:dd:ee:ff": "Apple TV"])
        XCTAssertEqual(DeviceNotes.note(for: device, in: notes), "Apple TV")
    }

    func testDeviceNoteUsesTemporaryIPWhenMACIsMissing() {
        let device = GatewayDevice(
            id: "192.168.2.88",
            ipAddress: "192.168.2.88",
            macAddress: nil,
            firstSeen: Date(timeIntervalSince1970: 1),
            lastSeen: Date(timeIntervalSince1970: 1)
        )
        var notes: [String: String] = [:]

        DeviceNotes.set("手机", for: device, in: &notes)

        XCTAssertEqual(notes, ["ip:192.168.2.88": "手机"])
        XCTAssertEqual(DeviceNotes.note(for: device, in: notes), "手机")
    }

    func testDeviceNoteMigratesTemporaryIPNoteToMACWithoutOverwritingExistingMACNote() {
        let device = GatewayDevice(
            id: "192.168.2.88",
            ipAddress: "192.168.2.88",
            macAddress: "AA:BB:CC:DD:EE:FF",
            firstSeen: Date(timeIntervalSince1970: 1),
            lastSeen: Date(timeIntervalSince1970: 1)
        )
        var notes = [
            "ip:192.168.2.88": "临时名字",
            "mac:aa:bb:cc:dd:ee:ff": "正式名字"
        ]

        DeviceNotes.migrateTemporaryIPNotes(for: [device], in: &notes)

        XCTAssertEqual(notes, ["mac:aa:bb:cc:dd:ee:ff": "正式名字"])
    }

    func testClearingDeviceNoteRemovesStoredValue() {
        let device = GatewayDevice(
            id: "192.168.2.88",
            ipAddress: "192.168.2.88",
            macAddress: "AA:BB:CC:DD:EE:FF",
            firstSeen: Date(timeIntervalSince1970: 1),
            lastSeen: Date(timeIntervalSince1970: 1)
        )
        var notes = ["mac:aa:bb:cc:dd:ee:ff": "Apple TV"]

        DeviceNotes.set("   ", for: device, in: &notes)

        XCTAssertTrue(notes.isEmpty)
    }


    func testNavigationIncludesTopologySection() {
        XCTAssertTrue(NavigationSection.allCases.contains(.topology))
        XCTAssertEqual(NavigationSection.topology.title, "拓扑图")
    }

    func testTopologyDeviceDisplayNamePrefersNoteThenIP() {
        let device = GatewayDevice(
            id: "192.168.2.88",
            ipAddress: "192.168.2.88",
            macAddress: "aa:bb:cc:dd:ee:ff",
            firstSeen: Date(timeIntervalSince1970: 1),
            lastSeen: Date(timeIntervalSince1970: 1)
        )

        XCTAssertEqual(TopologyDevicePresentation.displayName(for: device, note: "Apple TV"), "Apple TV")
        XCTAssertEqual(TopologyDevicePresentation.displayName(for: device, note: ""), "192.168.2.88")
    }

    func testTopologyDeviceLinkStatusMapping() {
        XCTAssertEqual(TopologyDevicePresentation.linkStatus(isRouted: true, isBlocked: false), .active)
        XCTAssertEqual(TopologyDevicePresentation.linkStatus(isRouted: false, isBlocked: false), .unconfirmed)
        XCTAssertEqual(TopologyDevicePresentation.linkStatus(isRouted: true, isBlocked: true), .blocked)
    }

    func testTopologyGatewayLinksMapVPNAndForwardingState() {
        let activeStatus = GatewayStatus(rawOutput: """
        == Config ==
        LAN interface: en0
        LAN IP:        192.168.2.66

        == VPN route for 8.8.8.8 ==
           interface: utun4

        == IPv4 forwarding ==
        net.inet.ip.forwarding: 1
        """)
        let inactiveStatus = GatewayStatus(rawOutput: """
        == VPN route for 8.8.8.8 ==
           interface: en0

        == IPv4 forwarding ==
        net.inet.ip.forwarding: 0
        """)

        XCTAssertEqual(TopologyGatewayLinks(status: activeStatus).vpn, .active)
        XCTAssertEqual(TopologyGatewayLinks(status: activeStatus).forwarding, .active)
        XCTAssertEqual(TopologyGatewayLinks(status: activeStatus).internet, .active)
        XCTAssertEqual(TopologyGatewayLinks(status: inactiveStatus).vpn, .inactive)
        XCTAssertEqual(TopologyGatewayLinks(status: inactiveStatus).forwarding, .inactive)
        XCTAssertEqual(TopologyGatewayLinks(status: inactiveStatus).internet, .inactive)
    }


    func testHopByHopTopologyContainsEveryVPNGatewayHop() {
        let status = GatewayStatus(rawOutput: """
        == Config ==
        LAN interface: en0
        LAN IP:        192.168.2.66

        == VPN route for 8.8.8.8 ==
           interface: utun4

        == IPv4 forwarding ==
        net.inet.ip.forwarding: 1
        """)

        let path = TopologyPath(status: status, homeGatewayIP: "192.168.2.1")

        XCTAssertEqual(path.hops.map(\.kind), [.homeGateway, .macMiniLAN, .nat, .vpnTunnel, .vpnExit, .internet])
        XCTAssertEqual(path.hops.map(\.title), ["家庭路由/AP/交换机", "Mac mini 内网口", "pf/NAT 转发", "VPN 隧道", "VPN 出口", "互联网"])
        XCTAssertEqual(path.hops[0].subtitle, "192.168.2.1")
        XCTAssertEqual(path.hops[1].subtitle, "en0 / 192.168.2.66")
        XCTAssertEqual(path.hops[3].subtitle, "utun4")
    }

    func testTopologyPathLinkStatusesReflectEachHopState() {
        let activeStatus = GatewayStatus(rawOutput: """
        == Config ==
        LAN interface: en0
        LAN IP:        192.168.2.66

        == VPN route for 8.8.8.8 ==
           interface: utun4

        == IPv4 forwarding ==
        net.inet.ip.forwarding: 1
        """)
        let inactiveStatus = GatewayStatus(rawOutput: """
        == Config ==
        LAN interface: en0
        LAN IP:        192.168.2.66

        == VPN route for 8.8.8.8 ==
           interface: en0

        == IPv4 forwarding ==
        net.inet.ip.forwarding: 0
        """)

        XCTAssertEqual(TopologyPath(status: activeStatus, homeGatewayIP: "192.168.2.1").links.map(\.status), [.active, .active, .active, .active, .active])
        XCTAssertEqual(TopologyPath(status: inactiveStatus, homeGatewayIP: "192.168.2.1").links.map(\.status), [.active, .inactive, .inactive, .inactive, .inactive])
    }

    func testParseDefaultHomeGatewayPrefersLANDefaultRoute() {
        let output = """
        Routing tables
        Internet:
        Destination        Gateway            Flags               Netif Expire
        default            link#24            UCSg                utun4
        default            192.168.2.1        UGScIg                en0
        192.168.2          link#7             UCS                   en0
        """

        XCTAssertEqual(GatewayService.parseDefaultHomeGateway(output: output, lanInterface: "en0", lanCIDR: "192.168.2.0/24"), "192.168.2.1")
    }

    func testParseDefaultHomeGatewayFallsBackToFirstLanAddress() {
        let output = """
        default            link#24            UCSg                utun4
        192.168.2.1        50:28:73:5a:b1:9e  UHLWIir               en0
        """

        XCTAssertEqual(GatewayService.parseDefaultHomeGateway(output: output, lanInterface: "en0", lanCIDR: "192.168.2.0/24"), "192.168.2.1")
    }


    func testTopologyOrientationDefaultsToHorizontal() {
        XCTAssertEqual(TopologyOrientation.defaultValue, .horizontal)
        XCTAssertEqual(TopologyOrientation.defaultRawValue, "horizontal")
    }

    func testTopologyOrientationTitlesAreChinese() {
        XCTAssertEqual(TopologyOrientation.horizontal.title, "横图")
        XCTAssertEqual(TopologyOrientation.vertical.title, "竖图")
    }

    func testTopologyOrientationLoadsSavedVerticalPreference() {
        let defaults = UserDefaults(suiteName: "TopologyOrientationTests-\(UUID().uuidString)")!
        defaults.set("vertical", forKey: TopologyOrientation.storageKey)

        XCTAssertEqual(TopologyOrientation.load(from: defaults), .vertical)
    }

    func testTopologyOrientationFallsBackToHorizontalForUnknownPreference() {
        let defaults = UserDefaults(suiteName: "TopologyOrientationTests-\(UUID().uuidString)")!
        defaults.set("diagonal", forKey: TopologyOrientation.storageKey)

        XCTAssertEqual(TopologyOrientation.load(from: defaults), .horizontal)
    }


    func testNavigationIncludesDiagnosticsSection() {
        XCTAssertTrue(NavigationSection.allCases.contains(.diagnostics))
        XCTAssertEqual(NavigationSection.diagnostics.title, "诊断")
    }

    func testParsePingOutputExtractsAverageLatencyAndPacketLoss() {
        let output = """
        5 packets transmitted, 4 packets received, 20.0% packet loss
        round-trip min/avg/max/stddev = 12.345/24.678/40.123/8.910 ms
        """

        let result = DiagnosticService.parsePingOutput(target: "1.1.1.1", output: output, exitCode: 0)

        XCTAssertEqual(result.target, "1.1.1.1")
        XCTAssertEqual(result.averageLatencyMs ?? -1, 24.678, accuracy: 0.001)
        XCTAssertEqual(result.packetLossPercent ?? -1, 20.0, accuracy: 0.001)
        XCTAssertEqual(result.status, .warning)
    }

    func testParsePingOutputMarksFailureWhenNoAverageLatency() {
        let output = "100% packet loss"

        let result = DiagnosticService.parsePingOutput(target: "8.8.8.8", output: output, exitCode: 2)

        XCTAssertEqual(result.status, .failed)
        XCTAssertNil(result.averageLatencyMs)
        XCTAssertEqual(result.packetLossPercent ?? -1, 100.0, accuracy: 0.001)
    }

    func testParseDNSOutputExtractsServerAndAddress() {
        let output = """
        Server:         192.168.2.1
        Address:        192.168.2.1#53

        Non-authoritative answer:
        Name:   apple.com
        Address: 17.253.144.10
        """

        let result = DiagnosticService.parseDNSOutput(domain: "apple.com", output: output, exitCode: 0, elapsedSeconds: 0.042)

        XCTAssertEqual(result.domain, "apple.com")
        XCTAssertEqual(result.resolvedAddress, "17.253.144.10")
        XCTAssertEqual(result.elapsedMs, 42, accuracy: 0.001)
        XCTAssertEqual(result.status, .ok)
    }

    func testParseDNSOutputMarksFailure() {
        let result = DiagnosticService.parseDNSOutput(domain: "youtube.com", output: "server can't find youtube.com", exitCode: 1, elapsedSeconds: 0.2)

        XCTAssertEqual(result.status, .failed)
        XCTAssertNil(result.resolvedAddress)
    }

    func testParseIPv6DefaultRouteDetectsRisk() {
        let output = """
        Routing tables
        Internet6:
        Destination                             Gateway                         Flags               Netif Expire
        default                                 fe80::1%en0                     UGcIg                 en0
        """

        let result = DiagnosticService.parseIPv6DefaultRoute(output: output, exitCode: 0)

        XCTAssertTrue(result.hasDefaultRoute)
        XCTAssertEqual(result.status, .warning)
        XCTAssertTrue(result.message.contains("en0"))
    }

    func testParseIPv6DefaultRouteMarksNoRiskWhenMissing() {
        let result = DiagnosticService.parseIPv6DefaultRoute(output: "Internet6:\n::1 link#1", exitCode: 0)

        XCTAssertFalse(result.hasDefaultRoute)
        XCTAssertEqual(result.status, .ok)
    }

    func testParseIPv6DefaultRouteTreatsVPNOnlyRouteAsLowRisk() {
        let output = """
        Routing tables
        Internet6:
        Destination                             Gateway                         Flags               Netif Expire
        default                                 fe80::%utun4                    UGcIg                 utun4
        """

        let result = DiagnosticService.parseIPv6DefaultRoute(output: output, exitCode: 0)

        XCTAssertTrue(result.hasDefaultRoute)
        XCTAssertEqual(result.status, .ok)
        XCTAssertTrue(result.message.contains("VPN"))
    }

    func testDownloadSpeedMbpsCalculation() {
        let result = DownloadSpeedResult(
            url: URL(string: "https://example.com/test.bin")!,
            bytes: 5_000_000,
            elapsedSeconds: 2,
            status: .ok,
            message: "完成"
        )

        XCTAssertEqual(result.mbps, 20.0, accuracy: 0.001)
    }

    func testDiagnosticRunSummaryReportsNormal() {
        let run = DiagnosticRun(
            status: GatewayStatus(rawOutput: """
            LAN interface: en0
            LAN IP:        192.168.2.66
            == VPN route for 8.8.8.8 ==
               interface: utun4
            net.inet.ip.forwarding: 1
            """),
            latencyResults: [LatencyResult(target: "1.1.1.1", averageLatencyMs: 20, packetLossPercent: 0, status: .ok, rawOutput: "")],
            dnsResults: [DNSResult(domain: "apple.com", resolvedAddress: "17.253.144.10", elapsedMs: 40, status: .ok, rawOutput: "")],
            downloadResult: DownloadSpeedResult(url: URL(string: "https://example.com/test.bin")!, bytes: 1_000_000, elapsedSeconds: 1, status: .ok, message: "完成"),
            uploadResult: UploadSpeedResult(url: URL(string: "https://example.com/upload")!, bytes: 1_000_000, elapsedSeconds: 1, status: .ok, message: "完成"),
            ipv6Risk: IPv6RiskResult(hasDefaultRoute: false, status: .ok, message: "未检测到 IPv6 默认路由"),
            detailedOutput: ""
        )

        XCTAssertEqual(run.overallStatus, .ok)
        XCTAssertEqual(run.summaryTitle, "网络可用")
    }

    func testDiagnosticRunSummaryRequiresActionForIPv6Risk() {
        let run = DiagnosticRun(
            status: GatewayStatus(rawOutput: """
            LAN interface: en0
            LAN IP:        192.168.2.66
            == VPN route for 8.8.8.8 ==
               interface: utun4
            net.inet.ip.forwarding: 1
            """),
            latencyResults: [LatencyResult(target: "1.1.1.1", averageLatencyMs: 20, packetLossPercent: 0, status: .ok, rawOutput: "")],
            dnsResults: [DNSResult(domain: "apple.com", resolvedAddress: "17.253.144.10", elapsedMs: 40, status: .ok, rawOutput: "")],
            downloadResult: DownloadSpeedResult(url: URL(string: "https://example.com/test.bin")!, bytes: 1_000_000, elapsedSeconds: 1, status: .ok, message: "完成"),
            uploadResult: UploadSpeedResult(url: URL(string: "https://example.com/upload")!, bytes: 1_000_000, elapsedSeconds: 1, status: .ok, message: "完成"),
            ipv6Risk: IPv6RiskResult(hasDefaultRoute: true, status: .warning, message: "可能存在 IPv6 绕过软路由风险"),
            detailedOutput: ""
        )

        XCTAssertEqual(run.overallStatus, .failed)
        XCTAssertEqual(run.summaryTitle, "需要处理")
    }

    func testDiagnosticRunIgnoresPingFailureWhenCoreNetworkWorks() {
        let run = DiagnosticRun(
            status: GatewayStatus(rawOutput: """
            LAN interface: en0
            LAN IP:        192.168.2.66
            == VPN route for 8.8.8.8 ==
               interface: utun4
            net.inet.ip.forwarding: 1
            """),
            latencyResults: [
                LatencyResult(target: "1.1.1.1", averageLatencyMs: nil, packetLossPercent: 100, status: .failed, rawOutput: "100% packet loss"),
                LatencyResult(target: "8.8.8.8", averageLatencyMs: nil, packetLossPercent: 100, status: .failed, rawOutput: "100% packet loss")
            ],
            dnsResults: [
                DNSResult(domain: "apple.com", resolvedAddress: "17.253.144.10", elapsedMs: 2342, status: .ok, rawOutput: ""),
                DNSResult(domain: "youtube.com", resolvedAddress: "142.251.218.142", elapsedMs: 2417, status: .ok, rawOutput: "")
            ],
            downloadResult: DownloadSpeedResult(url: URL(string: "https://example.com/test.bin")!, bytes: 5_000_000, elapsedSeconds: 3.73, status: .ok, message: "完成"),
            uploadResult: UploadSpeedResult(url: URL(string: "https://example.com/upload")!, bytes: 1_000_000, elapsedSeconds: 2.16, status: .ok, message: "完成"),
            ipv6Risk: IPv6RiskResult(hasDefaultRoute: false, status: .ok, message: "未检测到 IPv6 默认路由"),
            detailedOutput: ""
        )

        XCTAssertEqual(run.overallStatus, .ok)
        XCTAssertEqual(run.summaryTitle, "网络可用")
        XCTAssertTrue(run.summaryMessage.contains("延迟测试未返回"))
        XCTAssertEqual(run.latencyResults.first?.latencyText, "未返回")
        XCTAssertEqual(run.latencyResults.first?.displayStatus, .unknown)
        XCTAssertTrue(run.latencyResults.first?.diagnosticMessage.contains("可忽略") == true)
    }


    func testUploadSpeedMbpsCalculation() {
        let result = UploadSpeedResult(
            url: URL(string: "https://example.com/upload")!,
            bytes: 2_000_000,
            elapsedSeconds: 4,
            status: .ok,
            message: "完成"
        )

        XCTAssertEqual(result.mbps, 4.0, accuracy: 0.001)
        XCTAssertEqual(result.speedText, "4.0 Mbps")
    }

    func testDiagnosticRunReplacingUpdatesUploadResult() {
        let originalUpload = UploadSpeedResult(url: URL(string: "https://example.com/upload")!, bytes: 0, elapsedSeconds: 1, status: .failed, message: "失败")
        let newUpload = UploadSpeedResult(url: URL(string: "https://example.com/upload")!, bytes: 2_000_000, elapsedSeconds: 2, status: .ok, message: "完成")
        let run = DiagnosticRun(
            status: GatewayStatus(rawOutput: """
            LAN interface: en0
            LAN IP:        192.168.2.66
            == VPN route for 8.8.8.8 ==
               interface: utun4
            net.inet.ip.forwarding: 1
            """),
            latencyResults: [],
            dnsResults: [],
            downloadResult: nil,
            uploadResult: originalUpload,
            ipv6Risk: IPv6RiskResult(hasDefaultRoute: false, status: .ok, message: "未检测到 IPv6 默认路由"),
            detailedOutput: "旧输出"
        )

        let updated = run.replacing(uploadResult: newUpload, detail: "新上传输出")

        XCTAssertEqual(updated.uploadResult, newUpload)
        XCTAssertTrue(updated.detailedOutput.contains("旧输出"))
        XCTAssertTrue(updated.detailedOutput.contains("新上传输出"))
    }

    func testDiagnosticRunIncludesUploadStatusInSummary() {
        let run = DiagnosticRun(
            status: GatewayStatus(rawOutput: """
            LAN interface: en0
            LAN IP:        192.168.2.66
            == VPN route for 8.8.8.8 ==
               interface: utun4
            net.inet.ip.forwarding: 1
            """),
            latencyResults: [LatencyResult(target: "1.1.1.1", averageLatencyMs: 20, packetLossPercent: 0, status: .ok, rawOutput: "")],
            dnsResults: [DNSResult(domain: "apple.com", resolvedAddress: "17.253.144.10", elapsedMs: 40, status: .ok, rawOutput: "")],
            downloadResult: DownloadSpeedResult(url: URL(string: "https://example.com/test.bin")!, bytes: 1_000_000, elapsedSeconds: 1, status: .ok, message: "完成"),
            uploadResult: UploadSpeedResult(url: URL(string: "https://example.com/upload")!, bytes: 0, elapsedSeconds: 1, status: .failed, message: "上传测速失败"),
            ipv6Risk: IPv6RiskResult(hasDefaultRoute: false, status: .ok, message: "未检测到 IPv6 默认路由"),
            detailedOutput: ""
        )

        XCTAssertEqual(run.overallStatus, .failed)
        XCTAssertEqual(run.summaryTitle, "需要处理")
    }


    func testNavigationPlacesHelpAtTheEnd() {
        XCTAssertEqual(NavigationSection.allCases.last, .help)
        XCTAssertEqual(NavigationSection.help.title, "帮助")
        XCTAssertEqual(NavigationSection.help.subtitle, "使用说明")
    }

}

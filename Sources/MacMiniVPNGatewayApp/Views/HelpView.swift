import SwiftUI

struct HelpView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionTitle("帮助", subtitle: "Mac OS软路由使用说明书")
            guideCard(title: "1. 这个 App 是做什么的", icon: "network") {
                guideText("这是 A-tube 的灵感实验室的产品，是一款 Mac OS 软路由工具。它把 Mac mini 管理成一个可手动选择的 VPN 网关：家里的 Apple TV、手机、Windows 笔记本等设备，只要把网关指向这台 Mac，就可以通过 Mac 上的系统级 VPN 出口访问网络。")
            }
            guideCard(title: "2. 基本使用步骤", icon: "list.number") {
                guideText("第一步：在 Mac mini 上先连接 VPN，并确认 VPN 能正常访问外网。第二步：打开本 App，在“操作”里点击“启动网关”，仪表盘应显示“运行中”。第三步：记下仪表盘里的“内网地址”，这就是其它设备要填写的网关地址，例如 192.168.2.66。第四步：到需要走 VPN 的设备上，把网络配置从自动 DHCP 改成手动或静态，把“路由器/网关/默认网关”填成 Mac mini 的内网地址，IP 地址仍填写同网段的可用地址。第五步：回到 App 点击刷新，在“设备”或“拓扑图”中确认该设备出现。")
            }
            guideCard(title: "3. 配置案例", icon: "slider.horizontal.3") {
                guideText("假设家庭路由器是 192.168.2.1，Mac mini 内网地址是 192.168.2.66，家里网段是 192.168.2.0/24。某台 Apple TV 或电脑要走软路由，可这样填：IP 地址 192.168.2.88，子网掩码 255.255.255.0，路由器/默认网关 192.168.2.66，DNS 可填 192.168.2.1、1.1.1.1 或你常用的 DNS。关键点是：默认网关必须填 Mac mini，不是家庭路由器。")
            }
            guideCard(title: "4. 怎么判断是否运行正常", icon: "checkmark.seal") {
                guideText("仪表盘显示“运行中”表示内网接口、VPN 出口和 IPv4 转发都已就绪。拓扑图中每一跳显示连通，说明路径大体可用。有真实数据流时，连通链路才会出现轻微动画。")
            }
            guideCard(title: "5. 设备管理", icon: "desktopcomputer.and.macbook") {
                guideText("“正在经过网关”的设备来自 pf 转发状态，是近似判断。“未确认”表示设备在同网段可见，但未确认正在走软路由。可以给设备加备注，App 会优先按 MAC 地址记住名称。也可以临时阻止某个设备继续通过网关。")
            }
            guideCard(title: "6. 诊断和测速", icon: "stethoscope") {
                guideText("“诊断”会检查延迟、DNS、下载测速、上传测速和 IPv6 风险。测速只用于辅助排障，不是商用级精确测速。若某个测速目标不可用，可能只说明测速服务器失败，不一定是软路由坏了。")
            }
            guideCard(title: "7. IPv6 风险怎么看", icon: "point.3.filled.connected.trianglepath.dotted") {
                guideText("如果家庭路由器仍给设备发 IPv6，客户端可能绕过 IPv4 软路由。当前诊断会提示 IPv6 默认路由风险；后续会继续细分为内网口高风险和 utun 隧道低风险。App 不会自动关闭 IPv6，只给出提示。")
            }
            guideCard(title: "8. 常见问题", icon: "wrench.and.screwdriver") {
                guideText("如果视频卡顿，先看 VPN 是否已连接，再看拓扑图中 VPN 隧道和 pf/NAT 是否连通。如果设备没有出现在“正在经过网关”，检查该设备的默认网关是否确实指向 Mac mini。刷新状态会清零本页流量统计，但不会清除设备备注。")
            }
        }
    }

    private func guideCard<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(DashboardPalette.green)
                    .frame(width: 22)
                Text(title)
                    .font(.headline)
            }
            content()
        }
        .padding(14)
        .background(DashboardPalette.surface.opacity(0.82))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(DashboardPalette.line.opacity(0.32), lineWidth: 1)
        )
    }

    private func guideText(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.title)
                .fontWeight(.semibold)
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

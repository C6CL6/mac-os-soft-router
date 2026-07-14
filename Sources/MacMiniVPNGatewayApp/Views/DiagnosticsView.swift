import SwiftUI

struct DiagnosticsView: View {
    @ObservedObject var store: GatewayStore
    @State private var showDetails = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("诊断", subtitle: "一键检查 VPN 出口、延迟、DNS、下载/上传测速和 IPv6 绕路风险。")
            diagnosticHeader

            if let run = store.diagnosticRun {
                summaryPanel(run)
                diagnosticsGrid(run)
                potentialRiskPanel(run)
                DisclosureGroup("详细输出", isExpanded: $showDetails) {
                    Text(run.detailedOutput.isEmpty ? "暂无详细输出。" : run.detailedOutput)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(.regularMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            } else {
                emptyDiagnostics
            }
        }
    }

    private var diagnosticHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                statusPill(title: store.status.health.localizedTitle, status: diagnosticStatus(for: store.status.health))
                statusPill(title: "VPN \(store.status.vpnInterface ?? "未检测到")", status: store.status.vpnInterface?.hasPrefix("utun") == true ? .ok : .warning)
                statusPill(title: "内网 \(store.status.lanInterface ?? "未知")", status: store.status.lanInterface == nil ? .warning : .ok)
                Spacer()
                if let run = store.diagnosticRun {
                    Text(run.timestamp.formatted(date: .omitted, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                store.runDiagnostics()
            } label: {
                Label(store.isRunningDiagnostics ? "诊断中..." : "开始诊断", systemImage: "waveform.path.ecg")
            }
            .buttonStyle(.borderedProminent)
            .tint(DashboardPalette.green)
            .disabled(store.isRunningDiagnostics)

            if store.isRunningDiagnostics {
                ProgressView("正在检查延迟、DNS、IPv6、下载和上传测速...")
                    .controlSize(.small)
            }

            if let diagnosticError = store.diagnosticError {
                Text(diagnosticError)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
        .padding(14)
        .background(DashboardPalette.surface.opacity(0.82))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(DashboardPalette.line.opacity(0.32), lineWidth: 1)
        )
    }

    private func summaryPanel(_ run: DiagnosticRun) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon(for: run.overallStatus))
                .font(.largeTitle)
                .foregroundStyle(color(for: run.overallStatus))
                .frame(width: 48)
            VStack(alignment: .leading, spacing: 5) {
                Text(run.summaryTitle)
                    .font(.title)
                    .fontWeight(.semibold)
                Text(run.summaryMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .background(color(for: run.overallStatus).opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(color(for: run.overallStatus).opacity(0.36), lineWidth: 1)
        )
    }

    private func diagnosticsGrid(_ run: DiagnosticRun) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], alignment: .leading, spacing: 12) {
            ForEach(run.latencyResults) { result in
                resultCard(
                    title: "延迟 \(result.target)",
                    value: result.latencyText,
                    subtitle: result.diagnosticMessage,
                    status: result.displayStatus,
                    icon: "timer",
                    isRefreshing: store.rerunningDiagnosticItems.contains("latency:\(result.target)")
                ) {
                    store.rerunLatencyDiagnostic(target: result.target)
                }
            }
            ForEach(run.dnsResults) { result in
                resultCard(
                    title: "DNS \(result.domain)",
                    value: result.resolvedAddress ?? "解析失败",
                    subtitle: "耗时 \(result.elapsedText)",
                    status: result.status,
                    icon: "network",
                    isRefreshing: store.rerunningDiagnosticItems.contains("dns:\(result.domain)")
                ) {
                    store.rerunDNSDiagnostic(domain: result.domain)
                }
            }
            if let download = run.downloadResult {
                resultCard(title: "下载测速", value: download.speedText, subtitle: download.message, status: download.status, icon: "arrow.down.circle", isRefreshing: store.rerunningDiagnosticItems.contains("download")) {
                    store.rerunDownloadDiagnostic()
                }
            } else {
                resultCard(title: "下载测速", value: "未检测", subtitle: "本次诊断没有返回下载测速结果。", status: .unknown, icon: "arrow.down.circle", isRefreshing: store.rerunningDiagnosticItems.contains("download")) {
                    store.rerunDownloadDiagnostic()
                }
            }
            if let upload = run.uploadResult {
                resultCard(title: "上传测速", value: upload.speedText, subtitle: upload.message, status: upload.status, icon: "arrow.up.circle", isRefreshing: store.rerunningDiagnosticItems.contains("upload")) {
                    store.rerunUploadDiagnostic()
                }
            } else {
                resultCard(title: "上传测速", value: "未检测", subtitle: "本次诊断没有返回上传测速结果。", status: .unknown, icon: "arrow.up.circle", isRefreshing: store.rerunningDiagnosticItems.contains("upload")) {
                    store.rerunUploadDiagnostic()
                }
            }
        }
    }

    private func potentialRiskPanel(_ run: DiagnosticRun) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("潜在风险", systemImage: "exclamationmark.triangle")
                    .font(.headline)
                Spacer()
                Text(run.ipv6Risk.status.title)
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundStyle(color(for: run.ipv6Risk.status))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(color(for: run.ipv6Risk.status).opacity(0.12))
                    .clipShape(Capsule())
            }
            resultCard(
                title: "IPv6 绕路风险",
                value: run.ipv6Risk.status == .warning ? "需要处理" : "未发现",
                subtitle: run.ipv6Risk.message,
                status: run.ipv6Risk.status,
                icon: "point.3.filled.connected.trianglepath.dotted",
                isRefreshing: store.rerunningDiagnosticItems.contains("ipv6")
            ) {
                store.rerunIPv6Diagnostic()
            }
        }
    }

    private var emptyDiagnostics: some View {
        VStack(spacing: 10) {
            Image(systemName: "stethoscope")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("尚未运行诊断")
                .font(.headline)
            Text("点击“开始诊断”，检查当前 VPN 软路由的延迟、DNS、下载/上传测速和 IPv6 风险。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func resultCard(title: String, value: String, subtitle: String, status: DiagnosticStatus, icon: String, isRefreshing: Bool = false, action: (() -> Void)? = nil) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(color(for: status))
                Text(title)
                    .font(.headline)
                Spacer()
                Text(status.title)
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundStyle(color(for: status))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(color(for: status).opacity(0.12))
                    .clipShape(Capsule())
            }
            Text(value)
                .font(.title3)
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            if let action {
                Button(action: action) {
                    Label(isRefreshing ? "检测中..." : "重新检测", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isRefreshing || store.isRunningDiagnostics)
            }
        }
        .padding(14)
        .background(DashboardPalette.surface.opacity(0.82))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(color(for: status).opacity(0.28), lineWidth: 1)
        )
    }

    private func statusPill(title: String, status: DiagnosticStatus) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color(for: status))
                .frame(width: 7, height: 7)
            Text(title)
                .font(.caption)
                .fontWeight(.semibold)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(color(for: status).opacity(0.12))
        .clipShape(Capsule())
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

    private func diagnosticStatus(for health: GatewayHealth) -> DiagnosticStatus {
        switch health {
        case .active:
            return .ok
        case .partial:
            return .warning
        case .inactive:
            return .failed
        }
    }

    private func icon(for status: DiagnosticStatus) -> String {
        switch status {
        case .ok:
            return "checkmark.seal.fill"
        case .warning:
            return "exclamationmark.triangle.fill"
        case .failed:
            return "xmark.octagon.fill"
        case .unknown:
            return "questionmark.circle.fill"
        }
    }

    private func color(for status: DiagnosticStatus) -> Color {
        switch status {
        case .ok:
            return DashboardPalette.green
        case .warning:
            return DashboardPalette.warning
        case .failed:
            return DashboardPalette.brick
        case .unknown:
            return DashboardPalette.mutedText
        }
    }
}

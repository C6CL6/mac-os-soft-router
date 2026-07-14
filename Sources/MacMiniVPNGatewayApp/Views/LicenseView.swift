import SwiftUI

struct LicenseView: View {
    @ObservedObject var licenseStore: LicenseStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            planGrid
            activationPanel
            #if INTERNAL_BUILD
            adminPanel
            #endif
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("授权")
                .font(.title)
                .fontWeight(.semibold)
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: licenseStore.gatewayControlsEnabled ? "checkmark.seal.fill" : "lock.trianglebadge.exclamationmark.fill")
                    .font(.largeTitle)
                    .foregroundStyle(licenseStore.gatewayControlsEnabled ? DashboardPalette.green : DashboardPalette.brick)
                VStack(alignment: .leading, spacing: 4) {
                    Text(licenseStore.state.title)
                        .font(.title2)
                        .fontWeight(.semibold)
                    Text(licenseStore.state.detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(16)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private var planGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
            ForEach(LicensePlan.allCases) { plan in
                VStack(alignment: .leading, spacing: 8) {
                    Text(plan.localizedName)
                        .font(.headline)
                    Text(plan.priceText)
                        .font(.title3)
                        .fontWeight(.semibold)
                    Text("授权 \(plan.durationDays) 天")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DashboardPalette.surface.opacity(0.82))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(DashboardPalette.line.opacity(0.32), lineWidth: 1)
                )
            }
        }
    }

    private var activationPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("输入授权码")
                .font(.headline)
            HStack {
                TextField("MOSR-MONTH-20260808-XXXXXXXXXX", text: $licenseStore.licenseKeyInput)
                    .textFieldStyle(.roundedBorder)
                    .textSelection(.enabled)
                Button {
                    licenseStore.activate()
                } label: {
                    Label("激活", systemImage: "key.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(licenseStore.licenseKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if let activationMessage = licenseStore.activationMessage {
                Text(activationMessage)
                    .font(.callout)
                    .foregroundStyle(DashboardPalette.green)
            }

            if let activationError = licenseStore.activationError {
                Text(activationError)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
        .padding(14)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    #if INTERNAL_BUILD
    private var adminPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("管理员控制")
                .font(.headline)
            Toggle("启用收费限制", isOn: Binding(
                get: { licenseStore.billingGateEnabled },
                set: { licenseStore.billingGateEnabled = $0 }
            ))
            Text("关闭后，当前这台 Mac 不会因为试用到期或未授权而限制网关启停。这个开关用于测试、演示、内部机器或手动放行。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(DashboardPalette.surface.opacity(0.82))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(DashboardPalette.warning.opacity(0.28), lineWidth: 1)
        )
    }
    #endif
}

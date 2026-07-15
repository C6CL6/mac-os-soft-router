import AppKit
import LicenseCore
import SwiftUI

struct LicenseView: View {
    @ObservedObject var licenseStore: LicenseStore
    #if TEST_PAYMENT
    @State private var showsAdvancedSupport = false
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            planGrid
            #if ALIPAY_SANDBOX_PAYMENT
            if let store = licenseStore.alipaySandboxPaymentStore {
                AlipaySandboxPaymentPanel(store: store)
            } else if let configurationError = licenseStore.alipaySandboxConfigurationError {
                AlipaySandboxConfigurationErrorPanel(error: configurationError)
            }
            #elseif TEST_PAYMENT
            TestPaymentPanel(store: licenseStore.testPaymentStore)
            advancedSupportPanel
            #else
            machineLicensePanel
            activationPanel
            #endif
            #if INTERNAL_BUILD && !ALIPAY_SANDBOX_PAYMENT
            adminPanel
            #endif
        }
    }

    #if TEST_PAYMENT
    private var advancedSupportPanel: some View {
        DisclosureGroup("高级支持", isExpanded: $showsAdvancedSupport) {
            VStack(alignment: .leading, spacing: 12) {
                Text("自动购买和激活失败时再使用。默认不需要复制申请码或手动输入授权码。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                machineLicensePanel
                activationPanel
            }
            .padding(.top, 10)
        }
        .font(.headline)
        .padding(.vertical, 4)
    }
    #endif

    private var machineLicensePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("本机授权信息")
                .font(.headline)
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("机器码")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(licenseStore.machineCode)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                }
                Spacer()
                Button {
                    copyToPasteboard(licenseStore.machineCode)
                } label: {
                    Label("复制机器码", systemImage: "doc.on.doc")
                }
            }

            HStack(spacing: 18) {
                Label("已使用试用 \(licenseStore.trialDaysUsed) 天", systemImage: "clock")
                Label("剩余试用 \(licenseStore.trialDaysRemaining) 天", systemImage: "hourglass")
                Spacer()
                Button {
                    copyToPasteboard(licenseStore.authorizationRequestCode)
                } label: {
                    Label("复制授权申请码", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.borderedProminent)
            }
            .font(.callout)
        }
        .padding(14)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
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
                TextField("MOSR2.授权数据.签名", text: $licenseStore.licenseKeyInput)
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

    private func copyToPasteboard(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }

    #if INTERNAL_BUILD && !ALIPAY_SANDBOX_PAYMENT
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

#if ALIPAY_SANDBOX_PAYMENT
private struct AlipaySandboxPaymentPanel: View {
    @ObservedObject var store: TestPaymentPurchaseStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("支付宝沙箱", systemImage: "creditcard")
                    .font(.headline)
                Spacer()
                Text("不会产生真实扣款")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Picker("沙箱套餐", selection: $store.selectedPlan) {
                ForEach(LicensePlan.allCases) { plan in
                    Text("\(plan.localizedName) · \(plan.priceText)").tag(plan)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 10) {
                Button {
                    store.startPurchase()
                } label: {
                    Label("打开支付宝沙箱收银台", systemImage: "safari")
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.phase == .creating || store.phase == .waiting)

                if store.checkoutURL != nil {
                    Button {
                        store.reopenCheckout()
                    } label: {
                        Label("重新打开", systemImage: "arrow.up.forward.app")
                    }
                }
                if store.phase == .waiting {
                    Button {
                        store.cancelWaiting()
                    } label: {
                        Label("停止等待", systemImage: "xmark")
                    }
                }
                if store.phase == .creating || store.phase == .waiting {
                    ProgressView().controlSize(.small)
                }
                Spacer()
            }

            if !store.message.isEmpty {
                Text(store.message)
                    .font(.callout)
                    .foregroundStyle(store.phase == .failed ? DashboardPalette.brick : .secondary)
            }
        }
        .padding(14)
        .background(DashboardPalette.surface.opacity(0.82))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DashboardPalette.line.opacity(0.32), lineWidth: 1))
        .onAppear { store.resumePendingOrder() }
    }
}

private struct AlipaySandboxConfigurationErrorPanel: View {
    let error: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("支付宝沙箱", systemImage: "creditcard")
                .font(.headline)
            Text("不会产生真实扣款")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(error)
                .font(.callout)
                .foregroundStyle(DashboardPalette.brick)
        }
        .padding(14)
        .background(DashboardPalette.surface.opacity(0.82))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DashboardPalette.line.opacity(0.32), lineWidth: 1))
    }
}
#endif

#if TEST_PAYMENT
private struct TestPaymentPanel: View {
    @ObservedObject var store: TestPaymentPurchaseStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("本地测试购买", systemImage: "creditcard")
                    .font(.headline)
                Spacer()
                Text("不会真实扣款")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Picker("测试套餐", selection: $store.selectedPlan) {
                ForEach(LicensePlan.allCases) { plan in
                    Text("\(plan.localizedName) · \(plan.priceText)").tag(plan)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 10) {
                Button {
                    store.startPurchase()
                } label: {
                    Label("打开测试收银台", systemImage: "safari")
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.phase == .creating || store.phase == .waiting)

                if store.checkoutURL != nil {
                    Button {
                        store.reopenCheckout()
                    } label: {
                        Label("重新打开", systemImage: "arrow.up.forward.app")
                    }
                }
                if store.phase == .waiting {
                    Button {
                        store.cancelWaiting()
                    } label: {
                        Label("停止等待", systemImage: "xmark")
                    }
                }
                if store.phase == .creating || store.phase == .waiting {
                    ProgressView().controlSize(.small)
                }
                Spacer()
            }

            if !store.message.isEmpty {
                Text(store.message)
                    .font(.callout)
                    .foregroundStyle(store.phase == .failed ? DashboardPalette.brick : .secondary)
            }
        }
        .padding(14)
        .background(DashboardPalette.surface.opacity(0.82))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(DashboardPalette.line.opacity(0.32), lineWidth: 1))
        .onAppear { store.resumePendingOrder() }
    }
}
#endif

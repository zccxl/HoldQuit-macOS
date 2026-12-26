import HoldQuitCore
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    let state: AppState
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginProblem: String?
    @State private var availableHeight = NSScreen.main?.visibleFrame.height ?? 920
    @State private var page: Page = .general

    private enum Page: String, CaseIterable {
        case general = "通用"
        case library = "动画库"
        case apps = "应用规则"
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("设置", selection: $page) {
                ForEach(Page.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 308)
            .padding(.vertical, 16)
            Divider()
            switch page {
            case .general: general
            case .library: EffectPicker(state: state)
            case .apps: AppRules(state: state)
            }
        }
        .frame(width: 646, height: min(630, max(285, availableHeight - 64)))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            updateHeight()
            opensAtLogin = SMAppService.mainApp.status == .enabled
            state.library.reload()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeScreenNotification)) { _ in
            updateHeight()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            updateHeight()
        }
        .alert("动画库", isPresented: Binding(
            get: { state.library.message != nil },
            set: { if !$0 { state.library.message = nil } }
        )) {
            Button("好") { state.library.message = nil }
        } message: {
            Text(state.library.message ?? "")
        }
    }

    private var general: some View {
        @Bindable var settings = state.settings
        return Form {
            Section {
                statusRow
                HStack(spacing: 12) {
                    Text("按住时长")
                    Slider(value: duration, in: Settings.durationRange) { Text("按住时长") }
                        .labelsHidden()
                    Text("\(settings.holdDuration.formatted(.number.precision(.fractionLength(1...2)))) 秒")
                        .monospacedDigit()
                        .frame(width: 56, alignment: .trailing)
                }
                practiceRow
            }
            Section("退出动画") {
                HStack(spacing: 14) {
                    EffectThumbnail(effect: state.selectedEffect).frame(width: 90, height: 68)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(state.selectedEffect.name).fontWeight(.medium)
                        Text("默认动画").font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("预览") { state.previewEffect(state.selectedEffect) }
                    Button("打开动画库") { page = .library }
                }
                Picker("动画大小", selection: $settings.hudSize) {
                    ForEach(HUDSize.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section {
                Toggle("登录时启动", isOn: login)
                if let loginProblem {
                    Text(loginProblem).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func updateHeight() {
        if let screen = NSApp.keyWindow?.screen ?? NSScreen.main {
            availableHeight = screen.visibleFrame.height
        }
    }

    private var statusRow: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(statusColor)
                .frame(width: 9, height: 9)
                .accessibilityHidden(true)
            Text(state.health.title).fontWeight(.semibold)
            Spacer()
            switch state.health {
            case .needsPermission: Button("打开系统设置") { AppState.openPermissionSettings() }
            case .paused: Button("继续拦截") { state.settings.isEnabled = true }
            case .running, .failed: EmptyView()
            }
        }
    }

    private var statusColor: Color {
        switch state.health {
        case .running: .green
        case .paused: .secondary
        case .needsPermission, .failed: .orange
        }
    }

    private var practiceRow: some View {
        VStack(spacing: 2) {
            Text("在这个窗口里按住 ⌘Q 试试").fontWeight(.semibold)
            Text(practiceResult)
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private var practiceResult: String {
        guard state.health == .running else { return "拦截没有运行，暂时不能试" }
        guard let practice = state.practice else { return "只是试按，不会退出任何应用" }
        let held = practice.held.formatted(.number.precision(.fractionLength(2)))
        return "上次按了 \(held) 秒，\(practice.quits ? "会退出" : "不会退出")"
    }

    /// 滑块按 0.05 秒取整。
    private var duration: Binding<Double> {
        Binding {
            state.settings.holdDuration
        } set: { value in
            let rounded = (value * 20).rounded() / 20
            if rounded != state.settings.holdDuration { state.settings.holdDuration = rounded }
        }
    }

    private var login: Binding<Bool> {
        Binding {
            opensAtLogin
        } set: { on in
            let service = SMAppService.mainApp
            loginProblem = nil
            do {
                if on { try service.register() } else { try service.unregister() }
            } catch {
                loginProblem = "没有设置成功：\(error.localizedDescription)"
            }
            if on, service.status == .requiresApproval {
                loginProblem = "还需要在“系统设置 > 通用 > 登录项”里允许 HoldQuit"
            }
            opensAtLogin = service.status == .enabled
        }
    }
}

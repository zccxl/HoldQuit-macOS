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
        case community = "动画商店"
        case apps = "应用规则"

        var title: String {
            switch self {
            case .general: tr(rawValue, "General")
            case .library: tr(rawValue, "Library")
            case .community: tr(rawValue, "Store")
            case .apps: tr(rawValue, "App Rules")
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker(tr("设置", "Settings"), selection: $page) {
                ForEach(Page.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 428)
            .padding(.vertical, 16)
            Divider()
            switch page {
            case .general: general
            case .library: EffectPicker(state: state)
            case .community: CommunityView(state: state)
            case .apps: AppRules(state: state)
            }
        }
        .environment(\.locale, Locale(identifier: InterfaceLanguage.current == .zh ? "zh-Hans" : "en"))
        .id(state.settings.language)
        .onChange(of: state.community.selection, initial: true) {
            if state.community.selection != nil { page = .community }
        }
        .onChange(of: page) {
            if page != .community { state.community.selection = nil }
        }
        .frame(width: 646, height: min(666, max(285, availableHeight - 64)))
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
        .alert(tr("动画库", "Library"), isPresented: Binding(
            get: { state.library.message != nil },
            set: { if !$0 { state.library.message = nil } }
        )) {
            Button(tr("好", "OK")) { state.library.message = nil }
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
                    Text(tr("按住时长", "Hold duration"))
                    Slider(value: duration, in: Settings.durationRange) { Text(tr("按住时长", "Hold duration")) }
                        .labelsHidden()
                    Text(settings.holdDuration.formatted(.number.precision(.fractionLength(1...2))) + tr(" 秒", " s"))
                        .monospacedDigit()
                        .frame(width: 56, alignment: .trailing)
                }
                practiceRow
            }
            Section(tr("退出动画", "Quit effect")) {
                HStack(spacing: 14) {
                    EffectThumbnail(effect: state.selectedEffect).frame(width: 90, height: 68)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(state.selectedEffect.displayName).fontWeight(.medium)
                        Text(tr("默认动画", "Default effect")).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(tr("预览", "Preview")) { state.previewEffect(state.selectedEffect) }
                    Button(tr("打开动画库", "Open Library")) { page = .library }
                }
                Picker(tr("动画大小", "Effect size"), selection: $settings.hudSize) {
                    ForEach(HUDSize.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section {
                Picker(tr("界面语言", "Language"), selection: $settings.language) {
                    Text(tr("跟随系统", "System")).tag(InterfaceLanguage.system)
                    Text("简体中文").tag(InterfaceLanguage.zh)
                    Text("English").tag(InterfaceLanguage.en)
                }
                .pickerStyle(.segmented)
                Toggle(tr("登录时启动", "Launch at login"), isOn: login)
                if let loginProblem {
                    Text(loginProblem).font(.callout).foregroundStyle(.secondary)
                }
            }
            if state.updates.available {
                Section {
                    HStack {
                        Text("HoldQuit " + state.updates.version)
                        Spacer()
                        Button(tr("检查更新…", "Check for Updates…")) { state.updates.check() }
                            .disabled(!state.updates.canCheck)
                    }
                    Toggle(tr("自动检查更新", "Automatically check for updates"), isOn: Binding(
                        get: { state.updates.automatic },
                        set: { state.updates.automatic = $0 }
                    ))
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
            case .needsPermission: Button(tr("打开系统设置", "Open System Settings")) { AppState.openPermissionSettings() }
            case .paused: Button(tr("继续拦截", "Resume Protection")) { state.settings.isEnabled = true }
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
            Text(tr("在这个窗口里按住 ⌘Q 试试", "Hold ⌘Q in this window to try it")).fontWeight(.semibold)
            Text(practiceResult)
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private var practiceResult: String {
        guard state.health == .running else { return tr("拦截没有运行，暂时不能试", "Enable protection to try the shortcut") }
        guard let practice = state.practice else { return tr("只是试按，不会退出任何应用", "Your apps will stay open during this test") }
        let held = practice.held.formatted(.number.precision(.fractionLength(2)))
        return practice.quits
            ? tr("上次按了 \(held) 秒，会退出", "Held for \(held) s · Would quit")
            : tr("上次按了 \(held) 秒，不会退出", "Held for \(held) s · Would stay open")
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
                loginProblem = tr("没有设置成功：\(error.localizedDescription)", "Couldn’t update login settings. \(error.localizedDescription)")
            }
            if on, service.status == .requiresApproval {
                loginProblem = tr("还需要在“系统设置 > 通用 > 登录项”里允许 HoldQuit", "Allow HoldQuit in System Settings → General → Login Items.")
            }
            opensAtLogin = service.status == .enabled
        }
    }
}

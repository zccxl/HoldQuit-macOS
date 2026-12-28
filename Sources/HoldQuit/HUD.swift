import HoldQuitCore
import AppKit

/// 屏幕正中央的动画窗口。启动时就建好，按下 ⌘Q 时只需要显示。
@MainActor
final class HUD {
    private let panel: NSPanel
    let view = EffectView()
    // 只保留最近使用的六个应用；进程退出时立即移除。
    private var icons: [(pid: pid_t, icon: EffectIcon)] = []
    private var preparing: Task<Void, Never>?
    private var preparingPID: pid_t?
    private var presentedPID: pid_t?
    private var previewing: Task<Void, Never>?

    init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // 全屏应用有独立的空间，跨桌面显示时也要允许加入其他应用的全屏空间。
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [
            .canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .transient, .ignoresCycle,
        ]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.contentView = view
        view.onIdle = { [weak self] in self?.didFinish() }
    }

    func apply(style: EffectManifest, size: HUDSize) {
        view.style = style
        view.iconSize = 150 * size.scale
    }

    /// 只有前台且受保护的应用需要预热。位图分析和着色器初始化放到后台。
    func prepare(for app: NSRunningApplication?) {
        let pid = app?.processIdentifier
        if preparingPID == pid { return }
        preparing?.cancel()
        preparing = nil
        preparingPID = nil
        guard let app, let pid, cached(pid) == nil,
            let image = app.icon ?? NSApp.applicationIconImage,
            let bitmap = IconArt.bitmap(image) else { return }
        let seed = app.bundleIdentifier ?? app.localizedName ?? ""
        preparingPID = pid
        preparing = Task.detached(priority: .userInitiated) { [weak self] in
            guard !Task.isCancelled else { return }
            let prepared = IconArt.Prepared(icon: bitmap, seed: seed)
            guard !Task.isCancelled else { return }
            let icon = EffectIcon(prepared)
            await self?.store(icon, for: app)
        }
    }

    private func store(_ icon: sending EffectIcon?, for app: NSRunningApplication) {
        let pid = app.processIdentifier
        guard !Task.isCancelled, preparingPID == pid else { return }
        preparingPID = nil
        preparing = nil
        guard !app.isTerminated, let icon else { return }
        icons.append((pid, icon))
        if icons.count > 6 { icons.removeFirst() }
        if presentedPID == pid { view.supply(icon) }
    }

    private func cached(_ pid: pid_t) -> EffectIcon? {
        guard let index = icons.firstIndex(where: { $0.pid == pid }) else { return nil }
        let entry = icons.remove(at: index)
        icons.append(entry)
        return entry.icon
    }

    func forget(_ pid: pid_t) {
        icons.removeAll { $0.pid == pid }
        if preparingPID == pid { prepare(for: nil) }
    }

    func begin(for app: NSRunningApplication, duration: TimeInterval, startedAt: Double) {
        previewing?.cancel()
        presentedPID = app.processIdentifier
        let icon = cached(app.processIdentifier)
        if icon == nil { prepare(for: app) }
        present(for: app)
        let message = app.processIdentifier == getpid() ? tr("试按 ⌘Q", "Testing ⌘Q") : tr("按住 ⌘Q 退出“\(app.localizedName ?? "应用")”", "Hold ⌘Q to quit \(app.localizedName ?? "App")")
        view.hold(icon, message: message, duration: duration, startedAt: startedAt)
    }

    /// 按满了，播放最后那一下。
    func finish() {
        guard panel.isVisible else { return }
        view.burst()
    }

    /// 松早了，图标弹回原样，并说明怎么做。
    func bounceBack(_ message: String) {
        guard panel.isVisible else { return }
        view.bounceBack(message)
        announce(message)
    }

    func show(_ message: String, for app: NSRunningApplication, seconds: Double) {
        if !view.isBursting { present(for: app) }
        view.show(message, icon: cached(app.processIdentifier), seconds: seconds)
        announce(message)
    }

    func dismiss() {
        previewing?.cancel()
        view.reset()
    }

    /// 应用已经退出，正在显示的文字不用再留着；最后那一下照常播完。
    func dismissMessage() {
        if !view.isBursting { view.leave() }
    }

    /// 在设置里换动画时完整播放一遍。
    func preview(duration: TimeInterval, appID: String? = nil) {
        dismiss()
        previewing = Task {
            let icon: EffectIcon?
            if let appID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: appID),
                let bitmap = IconArt.bitmap(NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false))) {
                let prepared = await Task.detached(priority: .userInitiated) { IconArt.Prepared(icon: bitmap, seed: appID) }.value
                guard !Task.isCancelled else { return }
                icon = EffectIcon(prepared)
            } else {
                icon = EffectIcon.sample
            }
            guard !Task.isCancelled else { return }
            present(for: .current)
            view.hold(icon, message: tr("动画预览", "Effect preview"), duration: duration, startedAt: CACurrentMediaTime())
            try? await Task.sleep(for: .seconds(duration))
            if !Task.isCancelled { finish() }
        }
    }

    private func present(for app: NSRunningApplication) {
        guard let screen = (FrontWindow.screen(app.processIdentifier) ?? NSScreen.main)?.frame else { return }
        let side = min(view.iconSize * view.style.reach * 2, screen.width, screen.height).rounded(.down)
        // 上一次的提示还在其他显示器或空间时，先收起再重新定位。
        if panel.isVisible, !panel.isOnActiveSpace || !screen.contains(panel.frame) { panel.orderOut(nil) }
        panel.setFrame(
            NSRect(
                x: (screen.midX - side / 2).rounded(), y: (screen.midY - side / 2).rounded(), width: side, height: side),
            display: false)
        panel.orderFrontRegardless()
        #if DEBUG
        let wanted = panel.frame
        LogFile.shared.write("放在 \(wanted)，屏幕 \(screen)，系统认为 \(NSScreen.main?.frame ?? .zero)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [panel] in
            if panel.frame != wanted { LogFile.shared.write("0.2 秒后位置变成 \(panel.frame)") }
        }
        #endif
    }

    private func didFinish() {
        panel.orderOut(nil)
        presentedPID = nil
    }

    private func announce(_ message: String) {
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [
                .announcement: message.replacingOccurrences(of: "\n", with: "，"),
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
    }
}

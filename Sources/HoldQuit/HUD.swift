import HoldQuitCore
import AppKit

/// 屏幕正中央的动画窗口。首次预热时建好，按下 ⌘Q 时只需要显示。
@MainActor
final class HUD {
    private var panel: NSPanel?
    private(set) lazy var view = EffectView()
    // 连续切换时最多缓存六个应用，停下来后只保留受保护的前台应用。
    private var icons: [(pid: pid_t, icon: EffectIcon)] = []
    private var trimming: Task<Void, Never>?
    private let iconLoader = IconLoader()
    private var preparing: Task<Void, Never>?
    /// 包含已经预热好的目标，重复的应用激活和设置通知无需重排缓存或重设定时任务。
    private var targetPID: pid_t?
    private var presentedPID: pid_t?
    private var previewing: Task<Void, Never>?

    private func animationPanel() -> NSPanel {
        if let panel { return panel }
        let panel = NSPanel(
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
        self.panel = panel
        return panel
    }

    func apply(style: EffectManifest, size: HUDSize) {
        view.style = style
        view.iconSize = 150 * size.scale
    }

    /// 只有前台且受保护的应用需要预热。取图标、位图分析和着色器初始化都放到后台。
    func prepare(for app: NSRunningApplication?) {
        let pid = app?.processIdentifier
        guard pid != targetPID else { return }
        preparing?.cancel()
        preparing = nil
        targetPID = pid
        trimLater(keeping: pid)
        guard let app, let pid, cached(pid) == nil else { return }
        preparing = Task(priority: .userInitiated) { [weak self, iconLoader] in
            let icon = await iconLoader.prepare(for: app)
            self?.store(icon, for: app)
        }
        _ = animationPanel()
    }

    private func trimLater(keeping pid: pid_t?) {
        trimming?.cancel()
        trimming = nil
        guard icons.contains(where: { $0.pid != pid }) else { return }
        trimming = Task { [weak self] in
            try? await Task.sleep(for: .seconds(30))
            guard !Task.isCancelled else { return }
            self?.icons.removeAll { $0.pid != pid }
            self?.trimming = nil
        }
    }

    private func store(_ icon: sending EffectIcon?, for app: NSRunningApplication) {
        let pid = app.processIdentifier
        guard !Task.isCancelled, targetPID == pid else { return }
        preparing = nil
        guard !app.isTerminated, let icon else {
            targetPID = nil
            return
        }
        icons.append((pid, icon))
        if icons.count > 6 { icons.removeFirst() }
        if presentedPID == pid { view.supply(icon) }
    }

    private func cached(_ pid: pid_t) -> EffectIcon? {
        if let last = icons.last, last.pid == pid { return last.icon }
        guard let index = icons.firstIndex(where: { $0.pid == pid }) else { return nil }
        let entry = icons.remove(at: index)
        icons.append(entry)
        return entry.icon
    }

    func forget(_ pid: pid_t) {
        icons.removeAll { $0.pid == pid }
        if targetPID == pid { prepare(for: nil) }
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
        guard panel?.isVisible == true else { return }
        view.burst()
    }

    /// 松早了，图标弹回原样，并说明怎么做。
    func bounceBack(_ message: String) {
        guard panel?.isVisible == true else { return }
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
        if panel != nil { view.reset() }
    }

    /// 应用已经退出，正在显示的文字不用再留着；最后那一下照常播完。
    func dismissMessage() {
        if !view.isBursting { view.leave() }
    }

    /// 在设置里换动画时完整播放一遍。
    func preview(duration: TimeInterval, appID: String? = nil) {
        dismiss()
        previewing = Task.detached(priority: .userInitiated) { [weak self] in
            guard !Task.isCancelled else { return }
            let (bitmap, seed) = await Self.previewSource(appID)
            guard !Task.isCancelled else { return }
            let icon = bitmap.flatMap { EffectIcon(prewarming: IconArt.Prepared(icon: $0, seed: seed)) }
            await self?.playPreview(icon, duration: duration)
        }
    }

    private static func previewSource(_ appID: String?) -> (CGImage?, String) {
        if let appID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: appID),
            let bitmap = IconArt.bitmap(NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false))) {
            return (bitmap, appID)
        }
        return (IconArt.bitmap(EffectIcon.sampleImage), "com.apple.finder")
    }

    private func playPreview(_ icon: sending EffectIcon?, duration: TimeInterval) async {
        guard !Task.isCancelled else { return }
        present(for: .current)
        view.hold(icon, message: tr("动画预览", "Effect preview"), duration: duration, startedAt: CACurrentMediaTime())
        try? await Task.sleep(for: .seconds(duration))
        if !Task.isCancelled { finish() }
    }

    private func present(for app: NSRunningApplication) {
        let panel = animationPanel()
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
        panel?.orderOut(nil)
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

/// 快速切换应用时，前一次取图可能还没返回。串行处理，避免同时使用同一张 NSImage。
private actor IconLoader {
    func prepare(for app: NSRunningApplication) async -> sending EffectIcon? {
        guard !Task.isCancelled, !app.isTerminated else { return nil }
        let bitmap: CGImage?
        if let image = app.icon {
            guard !Task.isCancelled else { return nil }
            bitmap = autoreleasepool {
                guard let copy = image.copy() as? NSImage else { return nil }
                return IconArt.bitmap(copy)
            }
        } else {
            bitmap = await MainActor.run {
                guard !Task.isCancelled, let image = NSApp.applicationIconImage else { return nil }
                return IconArt.bitmap(image)
            }
        }
        guard !Task.isCancelled, let bitmap else { return nil }
        let seed = app.bundleIdentifier ?? app.localizedName ?? ""
        let prepared = IconArt.Prepared(icon: bitmap, seed: seed)
        guard !Task.isCancelled else { return nil }
        return EffectIcon(prewarming: prepared)
    }
}

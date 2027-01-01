import AppKit
import HoldQuitCore
import Observation

enum Health {
    case running, paused, needsPermission, failed

    var title: String {
        switch self {
        case .running: tr("正在拦截 ⌘Q", "Protecting ⌘Q")
        case .paused: tr("已暂停拦截", "Protection paused")
        case .needsPermission: tr("需要辅助功能权限", "Accessibility access required")
        case .failed: tr("拦截没有启动，正在重试", "Retrying shortcut protection…")
        }
    }
}

/// 把设置、监听、前台应用和退出控制连在一起。
@MainActor @Observable
final class AppState {
    let settings: Settings
    let library: EffectLibrary
    /// 打开设置或商店链接时才读取目录。
    @ObservationIgnored lazy var community = CommunityStore()
    let updates = AppUpdates()
    private(set) var health: Health = .needsPermission
    private(set) var practice: (held: TimeInterval, quits: Bool)?

    @ObservationIgnored var onHealthChange: () -> Void = {}
    @ObservationIgnored private let quitter: QuitController
    @ObservationIgnored private var tap: EventTap!
    @ObservationIgnored private var tapStatus: EventTap.Status = .stopped
    @ObservationIgnored private var healthTimer: Timer?
    @ObservationIgnored private var trusted = false
    @ObservationIgnored private var preparesEffects = false
    @ObservationIgnored private var sleeping = false
    @ObservationIgnored private var sessionInactive = false
    @ObservationIgnored private var quitKeyCode: Int64?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(settings: Settings) {
        self.settings = settings
        library = EffectLibrary()
        quitter = QuitController(settings: settings, library: library)
        tap = EventTap(
            onEffect: { [weak self] effect in
                DispatchQueue.main.async { self?.quitter.handle(effect) }
            },
            onStatus: { [weak self] status in
                DispatchQueue.main.async { self?.tapStatusChanged(status) }
            })
        quitter.onPractice = { [weak self] held, quits in self?.practice = (held, quits) }
        settings.onChange = { [weak self] in self?.applySettings() }
    }

    /// 尽早调用。这里只做开始拦截必需的事，动画由 startEffects 准备。
    func startProtection() {
        // 首次查询权限要等系统服务答复，首次读取布局也慢，而且只能在主线程进行。两件事同时做。
        if settings.isEnabled { DispatchQueue.global(qos: .userInteractive).async { _ = AXIsProcessTrusted() } }

        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.didActivateApplicationNotification) { state in
            state.updateFront()
            state.prepareFront()
        }
        observe(workspace, NSWorkspace.willSleepNotification) { state in
            state.sleeping = true
            state.suspend()
        }
        observe(workspace, NSWorkspace.didWakeNotification) { state in
            state.sleeping = false
            state.resume()
        }
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { state in
            state.sessionInactive = true
            state.suspend()
        }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { state in
            state.sessionInactive = false
            state.resume()
        }
        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.cancelGesture() }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.resume() }
        observe(NotificationCenter.default, .NSCalendarDayChanged) { _ in LogFile.shared.cleanUp() }
        observe(DistributedNotificationCenter.default(), KeyboardLayout.didChange) { $0.updateLayout() }

        updateLayout()
        updateFront()
        applySettings()
    }

    /// 菜单栏图标创建之后调用。
    func startEffects() {
        preparesEffects = true
        prepareFront()
        library.start()
    }

    private func updateHealthTimer() {
        guard settings.isEnabled, !sleeping, !sessionInactive else {
            healthTimer?.invalidate()
            healthTimer = nil
            return
        }
        guard healthTimer == nil else { return }
        // 权限被关掉或监听断开时系统不一定通知，定时核对一次。
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkHealth() }
        }
        timer.tolerance = 0.5
        healthTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    /// 在屏幕中央播放一遍当前选的动画。
    func previewEffect(_ effect: EffectManifest, appID: String? = nil) {
        quitter.preview(effect, appID: appID)
    }

    var selectedEffect: EffectManifest {
        library.catalog.resolve(defaultID: settings.effectID, appID: nil, assignments: [:])
    }

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestPermission() {
        // kAXTrustedCheckOptionPrompt 的值；它是全局变量，Swift 6 不允许直接引用。
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    static func openPermissionSettings() {
        NSWorkspace.shared.open(
            URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name,
        _ action: @escaping @MainActor (AppState) -> Void
    ) {
        observers.append(
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { action(self) } }
            })
    }

    private func applySettings() {
        tap.configure(duration: settings.holdDuration, excluded: Set(settings.excluded))
        updateHealthTimer()
        checkHealth()
        prepareFront()
    }

    private func cancelGesture() {
        tap.interrupt()
        quitter.interrupt()
    }

    private func suspend() {
        updateHealthTimer()
        cancelGesture()
        tap.ensure(running: false)
        quitter.hud.prepare(for: nil)
    }

    private func resume() {
        guard !sleeping, !sessionInactive else { return }
        cancelGesture()
        updateLayout()
        updateFront()
        updateHealthTimer()
        checkHealth()
        prepareFront()
        LogFile.shared.cleanUp()
    }

    private func updateLayout() {
        let code = KeyboardLayout.quitKeyCode()
        guard code != quitKeyCode else { return }
        if quitKeyCode != nil { quitter.interrupt() }
        quitKeyCode = code
        tap.setLayout(code)
        LogFile.shared.write("Q 键的键码是 \(code)")
    }

    private func updateFront() {
        let app = NSWorkspace.shared.frontmostApplication
        tap.setFront(
            app.map {
                HoldMachine.Target(
                    pid: $0.processIdentifier, bundleID: $0.bundleIdentifier,
                    isSelf: $0.processIdentifier == getpid())
            })
        #if DEBUG
        let click = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .leftMouseDown)
        LogFile.shared.write(
            "前台：\(app?.localizedName ?? "无")（进程 \(app?.processIdentifier ?? 0)），\(String(format: "%.1f", click)) 秒前点过鼠标")
        #endif
    }

    private func prepareFront() {
        guard preparesEffects, health == .running, !sleeping, !sessionInactive,
            let app = NSWorkspace.shared.frontmostApplication, !settings.isExcluded(app.bundleIdentifier)
        else {
            quitter.hud.prepare(for: nil)
            return
        }
        quitter.hud.prepare(for: app)
    }

    private func checkHealth() {
        guard !sleeping, !sessionInactive else { return }
        let wasTrusted = trusted
        trusted = settings.isEnabled && Self.isTrusted
        // 有权限时持续检查监听端口；失去权限时只需停一次。
        if trusted || wasTrusted { tap.ensure(running: trusted) }
        refreshHealth()
    }

    private func tapStatusChanged(_ status: EventTap.Status) {
        tapStatus = status
        refreshHealth()
    }

    private func refreshHealth() {
        let new: Health
        if !settings.isEnabled {
            new = .paused
        } else if !trusted {
            new = .needsPermission
        } else {
            switch tapStatus {
            case .running: new = .running
            case .failed: new = .failed
            case .stopped: return  // 正在启动，等监听线程回报
            }
        }
        guard new != health else { return }
        if health == .running { quitter.interrupt() }
        health = new
        prepareFront()
        LogFile.shared.write("状态：\(new.title)")
        onHealthChange()
    }
}

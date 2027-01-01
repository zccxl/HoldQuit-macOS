import HoldQuitCore
import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let state = AppState(settings: Settings())
    private var statusItem: StatusItemController!
    private var settingsWindow: NSWindow?
    private var readyToShowSettings = false
    private var settingsRequestedDuringLaunch = false
    private var pendingEffectID: String?

    /// AppKit 在 didFinishLaunching 之前还有不少准备工作。先开始拦截，界面留到后面创建。
    func applicationWillFinishLaunching(_ notification: Notification) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        LogFile.shared.cleanUp()
        LogFile.shared.write("HoldQuit \(version) 启动")
        state.startProtection()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if TestHooks.usesDarkAppearance { NSApp.appearance = NSAppearance(named: .darkAqua) }
        #endif
        NSApp.mainMenu = makeMenu()
        statusItem = StatusItemController(state: state) { [weak self] in self?.showSettings() }
        state.onHealthChange = { [weak self] in self?.statusItem.refresh() }
        state.settings.onLanguageChange = { [weak self] in
            guard let self else { return }
            NSApp.mainMenu = makeMenu()
            statusItem.refresh()
            settingsWindow?.title = tr("HoldQuit 设置", "HoldQuit Settings")
            state.library.reload()
        }
        state.startEffects()
        NotificationCenter.default.addObserver(self, selector: #selector(showPendingEffect),
            name: NSWindow.didEndSheetNotification, object: nil)

        // 等更新选项确认后再显示设置和系统辅助功能授权，避免两个提示同时出现。
        state.updates.start { [weak self] in
            guard let self else { return }
            let needsPermission = state.settings.isEnabled && !AppState.isTrusted
            if needsPermission { AppState.requestPermission() }
            readyToShowSettings = true
            if needsPermission || settingsRequestedDuringLaunch { showSettings() }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        #if DEBUG
        let scheme = "holdquit-dev"
        #else
        let scheme = "holdquit"
        #endif
        guard let id = urls.compactMap({ CommunityCatalog.effectID(from: $0, scheme: scheme) }).first else { return }
        pendingEffectID = id
        showSettings()
    }

    // Launch Services may deliver an open event before launch finishes or during editing.
    @objc private func showPendingEffect() {
        guard let id = pendingEffectID, let settingsWindow, settingsWindow.attachedSheet == nil else { return }
        pendingEffectID = nil
        state.community.selection = id
    }

    func applicationWillTerminate(_ notification: Notification) {
        LogFile.shared.write("HoldQuit 退出")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    private func showSettings() {
        guard readyToShowSettings else {
            settingsRequestedDuringLaunch = true
            return
        }
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(state: state)))
            window.title = tr("HoldQuit 设置", "HoldQuit Settings")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
        settingsWindow?.orderFrontRegardless()
        showPendingEffect()
    }

    /// 没有菜单栏图标以外的菜单，这里只为让 ⌘W 能关掉设置窗口。
    private func makeMenu() -> NSMenu {
        let window = NSMenu(title: tr("窗口", "Window"))
        window.addItem(withTitle: tr("关闭", "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let item = NSMenuItem()
        item.submenu = window
        let menu = NSMenu()
        menu.addItem(item)
        return menu
    }
}

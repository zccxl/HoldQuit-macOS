import HoldQuitCore
import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let state = AppState(settings: Settings())
    private var statusItem: StatusItemController!
    private var settingsWindow: NSWindow?
    private var pendingEffectID: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        LogFile.shared.cleanUp()
        LogFile.shared.write("HoldQuit \(version) 启动")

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
        state.start()
        state.updates.start()
        NotificationCenter.default.addObserver(self, selector: #selector(showPendingEffect),
            name: NSWindow.didEndSheetNotification, object: nil)
        showPendingEffect()

        if state.settings.isEnabled && !AppState.isTrusted {
            AppState.requestPermission()
            showSettings()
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
        showPendingEffect()
    }

    // Launch Services may deliver an open event before launch finishes or during editing.
    @objc private func showPendingEffect() {
        guard statusItem != nil, let id = pendingEffectID else { return }
        showSettings()
        guard settingsWindow?.attachedSheet == nil else { return }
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

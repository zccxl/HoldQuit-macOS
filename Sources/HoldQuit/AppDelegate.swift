import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let state = AppState(settings: Settings())
    private var statusItem: StatusItemController!
    private var settingsWindow: NSWindow?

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
        state.start()

        if state.settings.isEnabled && !AppState.isTrusted {
            AppState.requestPermission()
            showSettings()
        }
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
            window.title = "HoldQuit 设置"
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
        let window = NSMenu(title: "窗口")
        window.addItem(withTitle: "关闭", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let item = NSMenuItem()
        item.submenu = window
        let menu = NSMenu()
        menu.addItem(item)
        return menu
    }
}

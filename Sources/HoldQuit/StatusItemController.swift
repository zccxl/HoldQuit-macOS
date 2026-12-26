import HoldQuitCore
import AppKit

@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let state: AppState
    private let showSettings: () -> Void
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    init(state: AppState, showSettings: @escaping () -> Void) {
        self.state = state
        self.showSettings = showSettings
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        refresh()
    }

    func refresh() {
        item.button?.image = Self.image(for: state.health)
        item.button?.setAccessibilityLabel("HoldQuit · \(state.health.title)")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let status = NSMenuItem(title: state.health.title, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        if state.health == .needsPermission {
            menu.addItem(ClosureItem(tr("打开系统设置…", "Open System Settings…")) { AppState.openPermissionSettings() })
        }
        menu.addItem(.separator())

        // 点菜单栏不会切换前台应用，这里拿到的就是用户正在用的那个。
        let settings = state.settings
        if let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid(),
            let id = app.bundleIdentifier
        {
            let name = app.localizedName ?? id
            if settings.excluded.contains(id) {
                menu.addItem(ClosureItem(tr("恢复拦截“\(name)”", "Protect \(name)")) { settings.include(id) })
            } else {
                menu.addItem(ClosureItem(tr("不拦截“\(name)”", "Exclude \(name)")) { settings.exclude(id) })
            }
        }
        menu.addItem(
            ClosureItem(settings.isEnabled ? tr("暂停拦截", "Pause Protection") : tr("继续拦截", "Resume Protection")) { settings.isEnabled.toggle() })
        menu.addItem(.separator())
        menu.addItem(ClosureItem(tr("设置…", "Settings…"), key: ",") { [showSettings] in showSettings() })
        if state.updates.available {
            let updates = state.updates
            let check = ClosureItem(tr("检查更新…", "Check for Updates…")) { updates.check() }
            check.isEnabled = updates.canCheck
            menu.addItem(check)
        }
        menu.addItem(ClosureItem(tr("退出 HoldQuit", "Quit HoldQuit")) { NSApp.terminate(nil) })
    }

    /// 实心键帽是正在拦截，空心是暂停，叹号是需要处理。
    private static func image(for health: Health) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.set()
            let letter = NSBezierPath(ovalIn: NSRect(x: 5.6, y: 5.4, width: 6.4, height: 6.4))
            letter.move(to: NSPoint(x: 10, y: 9.9))
            letter.line(to: NSPoint(x: 12.6, y: 12.7))
            letter.lineWidth = 1.5
            letter.lineCapStyle = .round

            if health == .running {
                NSBezierPath(roundedRect: NSRect(x: 1.5, y: 1.5, width: 15, height: 15), xRadius: 4, yRadius: 4).fill()
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                letter.stroke()
                return true
            }
            let cap = NSBezierPath(roundedRect: NSRect(x: 2.2, y: 2.2, width: 13.6, height: 13.6), xRadius: 3.6, yRadius: 3.6)
            cap.lineWidth = 1.4
            cap.stroke()
            if health == .paused {
                letter.stroke()
            } else {
                let mark = NSBezierPath()
                mark.move(to: NSPoint(x: 9, y: 5.4))
                mark.line(to: NSPoint(x: 9, y: 9.8))
                mark.lineWidth = 1.8
                mark.lineCapStyle = .round
                mark.stroke()
                NSBezierPath(ovalIn: NSRect(x: 7.9, y: 11.6, width: 2.2, height: 2.2)).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

private final class ClosureItem: NSMenuItem {
    private let handler: @MainActor () -> Void

    init(_ title: String, key: String = "", handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
    }

    required init(coder: NSCoder) { fatalError() }

    @MainActor @objc private func run() { handler() }
}

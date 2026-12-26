// 端到端测试用的目标应用。--stubborn 模拟“有未保存内容，拒绝退出”。
import AppKit

final class Delegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    func applicationDidFinishLaunching(_ n: Notification) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 160), styleMask: [.titled], backing: .buffered, defer: false)
        window.title = "HoldQuit 自动测试"
        window.center()
        if let i = CommandLine.arguments.firstIndex(of: "--screen").flatMap({ Int(CommandLine.arguments[$0 + 1]) }) {
            let f = NSScreen.screens[i].visibleFrame
            window.setFrameOrigin(NSPoint(x: f.midX - 160, y: f.midY))
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        // 收到测试按键就写进文件，用来判断按键是否被放行。
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 90 { try? Data("got".utf8).write(to: URL(filePath: CommandLine.arguments[1])) }
            return nil
        }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        CommandLine.arguments.contains("--stubborn") ? .terminateCancel : .terminateNow
    }
}
let delegate = Delegate()
NSApplication.shared.delegate = delegate
NSApp.setActivationPolicy(.regular)
NSApp.run()

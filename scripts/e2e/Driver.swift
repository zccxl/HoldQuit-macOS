// 用合成按键驱动调试版 HoldQuit，逐个场景核对结果。
import AppKit

let fixtureApp = URL(filePath: CommandLine.arguments[1])
let shots = CommandLine.arguments[2]
let hudOwner = pid_t(CommandLine.arguments[3])!
let mode = CommandLine.arguments.count > 4 ? CommandLine.arguments[4] : ""
let F20: CGKeyCode = 90, command: CGKeyCode = 55
let source = CGEventSource(stateID: .hidSystemState)
var failures = 0

func pause(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }
func post(_ key: CGKeyCode, _ down: Bool, cmd: Bool, repeating: Bool = false) {
    let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)!
    e.flags = cmd ? .maskCommand : []
    if repeating { e.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
    e.post(tap: .cghidEventTap)
}
/// 模拟其他软件发出不带 ⌘ 的鼠标事件（原地不动）。它会冲掉系统记录的 ⌘ 状态，不应影响结果。
func noise() {
    let here = CGEvent(source: nil)!.location
    let e = CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: here, mouseButton: .left)!
    e.flags = []; e.post(tap: .cghidEventTap)
}
/// 像真实键盘一样按住：0.225 秒后开始重复。
func hold(_ seconds: Double, releaseCommandAt: Double? = nil, during: [(Double, () -> Void)] = []) {
    guard let front = NSWorkspace.shared.frontmostApplication,
        front.bundleIdentifier == "com.holdquit.fixture" || front.processIdentifier == hudOwner
    else {
        print("✗ 测试窗口已离开前台，停止发送按键")
        exit(2)
    }
    post(command, true, cmd: true); post(F20, true, cmd: true)
    if mode != "--fullscreen" { noise() }
    let start = Date(); var pending = during, cmd = true, nextRepeat = 0.225
    while -start.timeIntervalSinceNow < seconds {
        let t = -start.timeIntervalSinceNow
        if cmd, let at = releaseCommandAt, t >= at { post(command, false, cmd: false); cmd = false }
        if t >= nextRepeat { post(F20, true, cmd: cmd, repeating: true); nextRepeat += 0.03 }
        while let first = pending.first, t >= first.0 { first.1(); pending.removeFirst() }
        pause(0.005)
    }
    post(F20, false, cmd: cmd)
    if cmd { post(command, false, cmd: false) }
}
func launch(_ args: [String] = []) -> (app: NSRunningApplication, marker: String) {
    let marker = NSTemporaryDirectory() + UUID().uuidString
    let c = NSWorkspace.OpenConfiguration()
    c.createsNewApplicationInstance = true; c.arguments = [marker] + args
    var app: NSRunningApplication?
    NSWorkspace.shared.openApplication(at: fixtureApp, configuration: c) { a, _ in DispatchQueue.main.async { app = a } }
    let limit = Date().addingTimeInterval(6)
    while Date() < limit {
        pause(0.05)
        if let app, NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier { pause(0.35); return (app, marker) }
    }
    print("✗ 测试应用没能到前台，停止测试"); app?.forceTerminate(); exit(2)
}
/// 有人在用电脑时前台可能被抢走，这时结果没有意义，要说清楚而不是算通过。
func expectFront(_ a: NSRunningApplication) {
    if isFront(a) { return }
    let front = NSWorkspace.shared.frontmostApplication
    let click = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .leftMouseDown)
    check("测试应用在前台", false, String(format: "被 %@（进程 %d）占用，%.1f 秒前有人点过鼠标，请重跑", front?.localizedName ?? "无", front?.processIdentifier ?? 0, click))
    exit(2)
}
func waitIdle() {
    let limit = Date().addingTimeInterval(mode.isEmpty ? 60 : 5)
    let events: [CGEventType] = [.keyDown, .leftMouseDown, .mouseMoved, .scrollWheel]
    while events.contains(where: { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) < (mode.isEmpty ? 4 : 1.5) }) {
        if Date() >= limit {
            print("✗ 键鼠仍在使用，停止本轮测试")
            exit(2)
        }
        pause(0.1)
    }
}
func check(_ name: String, _ ok: Bool, _ detail: String = "") {
    print(ok ? "✓" : "✗", name, detail); if !ok { failures += 1 }
}
/// 只截 HoldQuit 自己的提示窗口，不拍屏幕上的其他内容。
func shoot(_ name: String) {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]] ?? []
    guard let w = list.first(where: { $0[kCGWindowOwnerPID] as? pid_t == hudOwner && ($0[kCGWindowBounds] as? [String: Double])?["Height"] ?? 0 > 40 }) else {
        check("提示可见（\(name)）", false); return
    }
    let b = w[kCGWindowBounds] as! [String: Double]
    check("提示可见（\(name)）", true, "x \(b["X"]!) y \(b["Y"]!) 宽 \(b["Width"]!) 高 \(b["Height"]!) 透明度 \(w[kCGWindowAlpha]!)")
    let p = Process(); p.executableURL = URL(filePath: "/usr/sbin/screencapture")
    p.arguments = ["-x", "-o", "-l\(w[kCGWindowNumber]!)", "\(shots)/\(name).png"]; try? p.run()
}
func bounds(of pid: pid_t) -> CGRect? {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]] ?? []
    return list.compactMap { w -> CGRect? in
        guard w[kCGWindowOwnerPID] as? pid_t == pid, let b = w[kCGWindowBounds] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: b)
    }.first { $0.height > 40 }
}
func display(_ r: CGRect?) -> CGDirectDisplayID? {
    guard let r else { return nil }
    var id: CGDirectDisplayID = 0, n: UInt32 = 0
    CGGetDisplaysWithPoint(CGPoint(x: r.midX, y: r.midY), 1, &id, &n)
    return n > 0 ? id : nil
}
func isFront(_ a: NSRunningApplication) -> Bool { NSWorkspace.shared.frontmostApplication?.processIdentifier == a.processIdentifier }

waitIdle()
/// 设置窗口里的所有文字。
func settingsTexts() -> [String] {
    func attr(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return v }
    func walk(_ e: AXUIElement) -> [String] {
        let own = attr(e, kAXRoleAttribute) as? String == kAXStaticTextRole ? [attr(e, kAXValueAttribute) as? String ?? ""] : []
        return own + ((attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? []).flatMap(walk)
    }
    return walk(AXUIElementCreateApplication(hudOwner))
}

func testScreens() {
    for i in NSScreen.screens.indices where NSScreen.screens.count > 1 {
        let f = launch(["--screen", "\(i)"]); expectFront(f.app); hold(0.12); pause(0.25)
        let place = bounds(of: hudOwner), app = display(bounds(of: f.app.processIdentifier)), hud = display(place)
        check("提示跟随应用所在的屏幕（\(NSScreen.screens[i].localizedName)）", app != nil && app == hud, "应用 \(app ?? 0) 提示 \(hud ?? 0)")
        if let place, let hud {
            let screen = CGDisplayBounds(hud)
            check("在屏幕正中央", abs(place.midX - screen.midX) <= 1 && abs(place.midY - screen.midY) <= 1, "偏差 \(place.midX - screen.midX), \(place.midY - screen.midY)")
        }
        f.app.forceTerminate(); pause(0.3)
    }
}
// 只检查当前空间的窗口，按从前到后的顺序验证提示盖在全屏窗口上。
func testFullScreen(_ index: Int) {
    let screen = NSScreen.screens[index]
    let target = launch(["--screen", "\(index)", "--fullscreen"])
    let ready = URL(filePath: target.marker + ".fullscreen")
    defer {
        target.app.forceTerminate()
        try? FileManager.default.removeItem(at: ready)
        pause(0.8)
    }
    let limit = Date().addingTimeInterval(6)
    while !FileManager.default.fileExists(atPath: ready.path), Date() < limit { pause(0.05) }
    guard let value = try? String(contentsOf: ready, encoding: .utf8), let number = Int(value) else {
        check("测试窗口进入原生全屏", false)
        return
    }
    guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
        check("读取测试屏幕编号", false)
        return
    }
    let frame = CGDisplayBounds(id)
    func checkHUD(_ phase: String) {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[CFString: Any]] ?? []
        let name = "\(screen.localizedName) 全屏\(phase)"
        guard let front = windows.firstIndex(where: {
            $0[kCGWindowOwnerPID] as? pid_t == target.app.processIdentifier && $0[kCGWindowNumber] as? Int == number
        }), let bounds = windows[front][kCGWindowBounds] as? NSDictionary,
            let window = CGRect(dictionaryRepresentation: bounds), display(window) == id
        else {
            check(name + "：目标窗口在指定屏幕", false)
            return
        }
        let visible = windows[..<front].contains { item in
            guard item[kCGWindowOwnerPID] as? pid_t == hudOwner, (item[kCGWindowAlpha] as? Double ?? 0) > 0,
                (item[kCGWindowLayer] as? Int ?? 0) >= NSWindow.Level.statusBar.rawValue,
                let bounds = item[kCGWindowBounds] as? NSDictionary, let rect = CGRect(dictionaryRepresentation: bounds)
            else { return false }
            return rect.height > 40 && abs(rect.midX - frame.midX) <= 1 && abs(rect.midY - frame.midY) <= 1
        }
        check(name + "：动画在全屏窗口上方且居中", visible && isFront(target.app))
    }
    expectFront(target.app)
    hold(0.18, during: [(0.12, { checkHUD("按住") })])
    pause(0.2)
    checkHUD("提前松开")
}

switch mode {
case "--fullscreen":
    for index in NSScreen.screens.indices { testFullScreen(index) }
    exit(failures == 0 ? 0 : 1)
case "--screens":
    for _ in 0..<4 {
        testScreens()
        for i in NSScreen.screens.indices {
            let f = launch(["--stubborn", "--screen", "\(i)"]); expectFront(f.app); hold(0.45); pause(2.8)
            let place = bounds(of: hudOwner), app = display(bounds(of: f.app.processIdentifier))
            let screen = CGDisplayBounds(app ?? 0)
            check("没退出的提示在应用屏幕中央", place.map { abs($0.midX - screen.midX) <= 1 && abs($0.midY - screen.midY) <= 1 } ?? false, "\(place ?? .zero)")
            f.app.forceTerminate(); pause(0.3)
        }
    }
    exit(failures == 0 ? 0 : 1)
case "--excluded", "--paused":
    let f = launch()
    expectFront(f.app)
    hold(0.5)
    pause(0.3)
    let passed = !f.app.isTerminated && FileManager.default.fileExists(atPath: f.marker)
    check(mode == "--paused" ? "暂停拦截：按键直接交给应用" : "例外应用：不退出，按键交给应用", passed)
    f.app.forceTerminate(); exit(failures == 0 ? 0 : 1)
case "--practice":
    let me = NSRunningApplication(processIdentifier: hudOwner)!
    NSWorkspace.shared.openApplication(at: me.bundleURL!, configuration: .init()) { _, _ in }
    let limit = Date().addingTimeInterval(4)
    while !isFront(me), Date() < limit { pause(0.05) }
    guard isFront(me) else { check("设置窗口到前台", false); exit(1) }
    pause(0.4); shoot("settings"); expectFront(me); hold(0.4); pause(0.3)
    let long = settingsTexts().first { $0.hasPrefix("上次按了") || $0.hasPrefix("Held for ") } ?? "没有结果"
    check("试按 0.4 秒：显示会退出，HoldQuit 自己不退出", (long.hasSuffix("，会退出") || long.hasSuffix("Would quit")) && !me.isTerminated, long)
    expectFront(me)
    hold(0.15); pause(0.3)
    let short = settingsTexts().first { $0.hasPrefix("上次按了") || $0.hasPrefix("Held for ") } ?? "没有结果"
    check("试按 0.15 秒：显示不会退出", (short.hasSuffix("不会退出") || short.hasSuffix("Would stay open")) && short != long, short)
    exit(failures == 0 ? 0 : 1)
default: break
}

do {
    let f = launch(); let start = Date(); var ended: Date?
    let token = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { n in
        if (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier == f.app.processIdentifier { ended = Date() }
    }
    expectFront(f.app); hold(0.6, during: [(0.12, { shoot("holding") }), (0.36, { shoot("burst") })]); pause(0.4)
    check("按住 0.6 秒：退出", f.app.isTerminated, ended.map { String(format: "按下到进程结束 %.2f 秒", $0.timeIntervalSince(start)) } ?? "")
    pause(0.1)
    check("动画播完后收起", bounds(of: hudOwner) == nil)
    check("按键没有漏给应用", !FileManager.default.fileExists(atPath: f.marker))
    NSWorkspace.shared.notificationCenter.removeObserver(token)
}
do {
    let f = launch(); hold(0.15); pause(0.45); shoot("early"); pause(0.3)
    check("按 0.15 秒：不退出", !f.app.isTerminated)
    expectFront(f.app); hold(0.6, releaseCommandAt: 0.1); pause(0.4)
    check("先松 ⌘、Q 继续按着：不退出", !f.app.isTerminated)
    check("松开 ⌘ 后 Q 没有漏给应用", !FileManager.default.fileExists(atPath: f.marker))
    expectFront(f.app)
    hold(0.5, during: [(0.08, {
        post(80, true, cmd: true)
        post(80, false, cmd: true)
    })])
    pause(0.15)
    check("中途按下 F19 取消退出", !f.app.isTerminated && bounds(of: hudOwner) == nil)
    expectFront(f.app)
    hold(0.5, during: [(0.08, {
        let shift = CGEvent(keyboardEventSource: source, virtualKey: 56, keyDown: true)!
        shift.flags = [.maskCommand, .maskShift]
        shift.post(tap: .cghidEventTap)
        post(56, false, cmd: true)
    })])
    pause(0.15)
    check("中途按下 Shift 取消退出", !f.app.isTerminated && bounds(of: hudOwner) == nil)
    check("两次取消后退出键都没有漏给应用", !FileManager.default.fileExists(atPath: f.marker))
    f.app.forceTerminate(); pause(0.3)
}
do {
    let back = launch(), front = launch()
    expectFront(front.app); hold(1.4); pause(0.3)
    check("一直按着 1.4 秒：只退出前面那个", front.app.isTerminated && !back.app.isTerminated)
    back.app.forceTerminate(); pause(0.3)
}
do {
    let back = launch(), front = launch()
    hold(0.6, during: [(0.08, { back.app.activate(options: []) ; back.app.activate(from: front.app) })]); pause(0.3)
    let switched = isFront(back.app)
    check("按住期间切换应用：都不退出", !front.app.isTerminated && !back.app.isTerminated && switched, switched ? "" : "切换没有生效，本项无效")
    back.app.forceTerminate(); front.app.forceTerminate(); pause(0.3)
}
testScreens()
do {
    let f = launch(["--stubborn"]); expectFront(f.app); hold(0.45); pause(2.8); shoot("stalled"); pause(0.4)
    check("应用拒绝退出：仍在运行", !f.app.isTerminated)
    let b = launch()
    hold(0.1)
    pause(0.15)
    f.app.forceTerminate()
    pause(0.35)
    check("前一个应用退出不会收掉新提示", bounds(of: hudOwner) != nil)
    b.app.forceTerminate()
    pause(0.2)
}
exit(failures == 0 ? 0 : 1)

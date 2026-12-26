import Testing
@testable import HoldQuitCore

private let chrome = HoldMachine.Target(pid: 10, bundleID: "com.google.Chrome")
private let mail = HoldMachine.Target(pid: 20, bundleID: "com.apple.mail")

@Suite struct HoldMachineTests {
    var machine = HoldMachine()

    private mutating func press(_ target: HoldMachine.Target? = chrome, at now: Double = 0) -> HoldMachine.Response {
        machine.keyDown(isShortcut: true, isRepeat: false, now: now, target: target)
    }

    private mutating func repeatKey(shortcut: Bool = true, _ target: HoldMachine.Target? = chrome, at now: Double) -> HoldMachine.Response {
        machine.keyDown(isShortcut: shortcut, isRepeat: true, now: now, target: target)
    }

    private mutating func deadline(_ token: Int = 1, trusted: Bool = true, at now: Double = 0.3) -> [HoldMachine.Effect] {
        machine.deadline(token: token, isTrustworthy: trusted, now: now)
    }

    @Test mutating func 按满时长后退出() {
        #expect(press() == .init(swallow: true, effects: [.began(.init(target: chrome, start: 0, duration: 0.3, token: 1))]))
        #expect(deadline() == [.completed(chrome)])
        #expect(machine.keyUp(now: 0.5) == .init(swallow: true, effects: [.released(chrome, held: 0.5)]))
    }

    @Test mutating func 松早了就取消_到点也不会退出() {
        _ = press()
        #expect(machine.keyUp(now: 0.2) == .init(swallow: true, effects: [.cancelled(chrome, .released, held: 0.2)]))
        #expect(deadline() == [])
    }

    @Test mutating func 先松开Command也会取消_并吞掉后续的q() {
        _ = press()
        #expect(machine.commandReleased(now: 0.1) == [.cancelled(chrome, .released, held: 0.1)])
        #expect(repeatKey(shortcut: false, at: 0.25) == .init(swallow: true))
        #expect(deadline() == [])
        #expect(machine.keyUp(now: 0.4).swallow)
        // 之后正常打字不受影响
        #expect(!machine.keyDown(isShortcut: false, isRepeat: false, now: 1, target: chrome).swallow)
    }

    @Test mutating func 监听中断后不退出() {
        _ = press()
        #expect(machine.interrupted(now: 0.1) == [.cancelled(chrome, .interrupted, held: 0.1)])
        #expect(deadline() == [])
    }

    @Test mutating func 到点时监听不可信则不退出() {
        _ = press()
        #expect(deadline(trusted: false) == [.cancelled(chrome, .interrupted, held: 0.3)])
    }

    @Test mutating func 旧计时不影响新的一次() {
        _ = press(at: 0)
        _ = machine.keyUp(now: 0.1)
        #expect(press(at: 0.2).effects == [.began(.init(target: chrome, start: 0.2, duration: 0.3, token: 2))])
        #expect(deadline(1, at: 0.3) == [])
        #expect(deadline(2, at: 0.5) == [.completed(chrome)])
    }

    @Test mutating func 按住期间切换应用则取消() {
        _ = press()
        #expect(machine.focusChanged(to: 10, now: 0.1) == [])
        #expect(machine.focusChanged(to: 20, now: 0.1) == [.cancelled(chrome, .focusChanged, held: 0.1)])
        #expect(deadline() == [])
    }

    @Test mutating func 一直按着只退出一个应用() {
        _ = press()
        _ = deadline()
        #expect(repeatKey(mail, at: 0.4) == .init(swallow: true))
        #expect(repeatKey(mail, at: 0.9) == .init(swallow: true))
        #expect(deadline(1, at: 1.2) == [])
    }

    @Test mutating func 例外应用退出后_重复按键不会牵连下一个应用() {
        #expect(press(nil) == .init(swallow: false))
        #expect(repeatKey(nil, at: 0.25) == .init(swallow: false))
        #expect(repeatKey(mail, at: 0.3) == .init(swallow: true))
        #expect(!machine.isHolding)
    }

    @Test mutating func 松开事件丢失后_下一次按下仍然有效() {
        _ = press()
        _ = deadline()
        #expect(press(mail, at: 5) == .init(swallow: true, effects: [.began(.init(target: mail, start: 5, duration: 0.3, token: 2))]))
    }

    @Test mutating func 按住中又收到新的按下_旧的作废() {
        _ = press()
        #expect(press(at: 0.2).effects == [.cancelled(chrome, .interrupted, held: 0.2), .began(.init(target: chrome, start: 0.2, duration: 0.3, token: 2))])
        #expect(deadline(1) == [])
    }

    @Test mutating func 普通的q和例外应用直接放行() {
        #expect(!machine.keyDown(isShortcut: false, isRepeat: false, now: 0, target: chrome).swallow)
        #expect(!machine.keyUp(now: 0.1).swallow)
        #expect(!press(nil).swallow)
        #expect(!machine.keyUp(now: 0.1).swallow)
    }

    @Test mutating func 停止拦截时取消() {
        _ = press()
        #expect(machine.stop(now: 0.1) == [.cancelled(chrome, .stopped, held: 0.1)])
    }

    @Test mutating func 先松Command再松Q_只报告一次松手() {
        _ = press()
        _ = deadline()
        #expect(machine.commandReleased(now: 0.34) == [.released(chrome, held: 0.34)])
        #expect(machine.keyUp(now: 0.4) == .init(swallow: true))
    }

    @Test mutating func 达到阈值后先松手也只完成一次() {
        for (index, t) in [0.499, 0.500, 0.501, 0.548].enumerated() {
            for commandFirst in [true, false] {
                _ = machine.keyDown(isShortcut: true, isRepeat: false, now: 0, target: chrome, duration: 0.5)
                let effects = commandFirst ? machine.commandReleased(now: t) : machine.keyUp(now: t).effects
                if index == 0 {
                    #expect(effects == [.cancelled(chrome, .released, held: t)])
                } else {
                    #expect(effects == [.completed(chrome), .released(chrome, held: t)])
                }
                #expect(deadline(index * 2 + (commandFirst ? 1 : 2), at: 0.56).isEmpty)
                #expect(machine.keyUp(now: 0.6).effects.isEmpty)
            }
        }
    }

    @Test mutating func 非零起点精确到纳秒的边界() {
        let start = 564_742_000_000_001.0
        let end = start + 300_000_000
        _ = press(at: start / 1e9)
        #expect(deadline(at: (end - 1) / 1e9).isEmpty)
        #expect(machine.keyUp(now: end / 1e9).effects.first == .completed(chrome))
        #expect(deadline(at: end / 1e9).isEmpty)

        _ = press(at: start / 1e9)
        #expect(machine.keyUp(now: (end - 1) / 1e9).effects.first != .completed(chrome))
        #expect(deadline(2, at: end / 1e9).isEmpty)
    }

    @Test mutating func 不可信的松手不能完成() {
        _ = press()
        #expect(machine.keyUp(now: 0.4, isTrustworthy: false).effects == [.cancelled(chrome, .interrupted, held: 0.4)])
        _ = press()
        #expect(machine.commandReleased(now: 0.5, isTrustworthy: false) == [.cancelled(chrome, .interrupted, held: 0.5)])
    }

    @Test mutating func 换布局时吞掉旧键的重复和松开() {
        _ = press()
        #expect(machine.layoutChanged(to: 12, now: 0.01).isEmpty)
        #expect(machine.layoutChanged(to: 0, now: 0.05) == [.cancelled(chrome, .layoutChanged, held: 0.05)])
        #expect(deadline().isEmpty)
        let new = machine.keyDown(isShortcut: true, isRepeat: false, now: 1, target: mail, code: 0)
        #expect(new.swallow)
        #expect(repeatKey(at: 1.1).swallow)
        #expect(machine.keyUp(now: 1.2, code: 12) == .init(swallow: true))
        #expect(deadline(2, at: 1.31) == [.completed(mail)])
        #expect(machine.keyUp(now: 1.5, code: 0).swallow)
        #expect(!machine.keyDown(isShortcut: false, isRepeat: false, now: 2, target: mail, code: 12).swallow)
    }

    @Test mutating func 手势期间修改例外() {
        _ = press()
        #expect(machine.exclusionsChanged(["com.apple.mail"], now: 0.1).isEmpty)
        #expect(machine.exclusionsChanged(["com.google.Chrome"], now: 0.2) == [.cancelled(chrome, .excluded, held: 0.2)])
        #expect(deadline().isEmpty)
        #expect(machine.keyUp(now: 0.5).swallow)
    }

    @Test mutating func 其他按键会放行并取消手势() {
        _ = press()
        let w = machine.keyDown(isShortcut: false, isRepeat: false, now: 0.1, target: chrome, code: 13)
        #expect(w == .init(swallow: false, effects: [.cancelled(chrome, .otherKey, held: 0.1)]))
        #expect(!machine.keyUp(now: 0.2, code: 13).swallow)
        #expect(repeatKey(at: 0.25).swallow)
        #expect(deadline().isEmpty)
        #expect(machine.keyUp(now: 0.4).swallow)
        _ = press()
        #expect(machine.otherKey(now: 0.1) == [.cancelled(chrome, .otherKey, held: 0.1)])
        #expect(deadline(2).isEmpty)
    }

    @Test mutating func 前台未知时整次吞掉() {
        machine.suppressShortcut(code: 12)
        #expect(repeatKey(at: 0.2).swallow)
        #expect(!machine.isHolding)
        #expect(machine.keyUp(now: 0.4) == .init(swallow: true))
        #expect(press().swallow)
        #expect(deadline(at: 0.29).isEmpty)
        #expect(deadline(at: 0.3) == [.completed(chrome)])
    }
}

@Suite struct LogRetentionTests {
    @Test func 只保留期限内的行() {
        let text = "2026-11-01 08:00:00.000 旧\n2026-11-24 08:00:00.000 边界\n2026-12-24 08:00:00.000 新\n"
        #expect(LogRetention.trim(text, cutoffDay: "2026-11-24") == "2026-11-24 08:00:00.000 边界\n2026-12-24 08:00:00.000 新\n")
        #expect(LogRetention.trim(text, cutoffDay: "2027-01-01") == "")
    }

    @Test func 识别旧版日志() {
        #expect(LogRetention.isLegacy("[04:30:01.217] 按住开始"))
        #expect(!LogRetention.isLegacy("2026-12-24 08:00:00.000 启动"))
    }
}

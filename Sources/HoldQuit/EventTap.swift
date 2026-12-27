import AppKit
import Carbon.HIToolbox
import HoldQuitCore

/// 键盘监听。跑在独立线程上，界面再忙也不会耽误按键。
///
/// 只有新的退出快捷键才需要解析目标进程；HUD 和退出请求转到主线程处理。
final class EventTap: @unchecked Sendable {
    enum Status: Sendable {
        case stopped, running, failed
    }

    private let onEffect: @Sendable (HoldMachine.Effect) -> Void
    private let onStatus: @Sendable (Status) -> Void
    private var runLoop: CFRunLoop!

    // 以下只在监听线程上访问。
    private var machine = HoldMachine()
    private var duration = 0.3
    private var excluded = Set<String>()
    private var front: HoldMachine.Target?
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var timer: CFRunLoopTimer?
    private var wasSecureInput = false
    private var reportedStatus: Status = .stopped

    init(
        onEffect: @escaping @Sendable (HoldMachine.Effect) -> Void,
        onStatus: @escaping @Sendable (Status) -> Void
    ) {
        self.onEffect = onEffect
        self.onStatus = onStatus

        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [unowned self] in
            runLoop = CFRunLoopGetCurrent()
            // 没有监听时也要让 run loop 活着。
            RunLoop.current.add(NSMachPort(), forMode: .common)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "HoldQuit.EventTap"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
    }

    // MARK: 主线程调用

    func configure(duration: TimeInterval, excluded: Set<String>) {
        perform { tap in
            tap.duration = duration
            tap.excluded = excluded
            tap.emit(tap.machine.exclusionsChanged(excluded, now: CACurrentMediaTime()))
        }
    }

    func setLayout(_ code: Int64) {
        perform { tap in
            tap.emit(tap.machine.layoutChanged(to: code, now: CACurrentMediaTime()))
        }
    }

    func setFront(_ target: HoldMachine.Target?) {
        perform { tap in
            tap.front = target
            tap.emit(tap.machine.focusChanged(to: target?.pid, now: CACurrentMediaTime()))
        }
    }

    func interrupt() {
        perform { tap in
            tap.emit(tap.machine.interrupted(now: CACurrentMediaTime()))
        }
    }

    /// 让监听达到应有的状态：该运行就确保它真的在运行，断了就重建。
    func ensure(running shouldRun: Bool) {
        perform { tap in
            let status = shouldRun ? tap.startIfNeeded() : tap.stop()
            guard status != tap.reportedStatus else { return }
            tap.reportedStatus = status
            tap.onStatus(status)
        }
    }

    private func perform(_ work: @escaping @Sendable (EventTap) -> Void) {
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue) { [self] in work(self) }
        CFRunLoopWakeUp(runLoop)
    }

    // MARK: 监听线程

    private func startIfNeeded() -> Status {
        if let port, CFMachPortIsValid(port) {
            if CGEvent.tapIsEnabled(tap: port) { return .running }
            emit(machine.interrupted(now: CACurrentMediaTime()))
            CGEvent.tapEnable(tap: port, enable: true)
            if CGEvent.tapIsEnabled(tap: port) { return .running }
        }
        tearDown()

        let mask: CGEventMask =
            1 << CGEventType.keyDown.rawValue
            | 1 << CGEventType.keyUp.rawValue
            | 1 << CGEventType.flagsChanged.rawValue
        let callback: CGEventTapCallBack = { _, type, event, context in
            let tap = Unmanaged<EventTap>.fromOpaque(context!).takeUnretainedValue()
            return tap.handle(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        guard
            let port = CGEvent.tapCreate(
                tap: .cgAnnotatedSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: mask, callback: callback,
                userInfo: Unmanaged.passUnretained(self).toOpaque()),
            let source = CFMachPortCreateRunLoopSource(nil, port, 0)
        else { return .failed }

        self.port = port
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return CGEvent.tapIsEnabled(tap: port) ? .running : .failed
    }

    private func stop() -> Status {
        emit(machine.stop(now: CACurrentMediaTime()))
        tearDown()
        return .stopped
    }

    private func tearDown() {
        // 无效端口走不到禁用回调，重建之前也必须取消手势。
        emit(machine.interrupted(now: CACurrentMediaTime()))
        cancelTimer()
        if let port {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes) }
        port = nil
        source = nil
    }

    /// - Returns: 是否吞掉这个事件。
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let received = CACurrentMediaTime()
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            emit(machine.interrupted(now: received))
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return false
        }
        // 实体按键的时间戳以启动后的纳秒计。部分合成事件时间戳为零。
        let timestamp = Double(event.timestamp) / 1_000_000_000
        let now = timestamp > 0 && timestamp <= received ? timestamp : received
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        switch type {
        case .flagsChanged:
            if !event.flags.intersection([.maskShift, .maskControl, .maskAlternate, .maskSecondaryFn]).isEmpty
                || code == kVK_CapsLock {
                emit(machine.otherKey(now: now))
            } else if !event.flags.contains(.maskCommand) {
                emit(machine.commandReleased(now: now, isTrustworthy: canFinish))
            }
            return false

        case .keyDown:
            let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            let shortcut = code == machine.quitKeyCode && Self.isPlainCommand(event.flags)
            if repeated, machine.isCaptured(code) { return true }
            var target: HoldMachine.Target?
            if shortcut {
                guard let app = eventTarget(event) else {
                    // 无法核对前台时保护本次按键，不能把它直接送给刚切入的应用。
                    if !repeated { emit(machine.interrupted(now: now)) }
                    machine.suppressShortcut(code: code)
                    return true
                }
                if app.bundleID.map(excluded.contains) != true { target = app }
                #if DEBUG
                if !TestHooks.allows(app) { target = nil }
                #endif
                // 过期的按下事件不能在收到时就触发退出。松开仍按它自己的时间戳处理。
                if target != nil, !repeated, received - now >= duration {
                    emit(machine.interrupted(now: received))
                    machine.suppressShortcut(code: code)
                    return true
                }
            }
            let response = machine.keyDown(
                isShortcut: shortcut, isRepeat: repeated, now: now, target: target, code: code, duration: duration)
            emit(response.effects)
            return response.swallow

        case .keyUp:
            let response = machine.keyUp(now: now, code: code, isTrustworthy: code != machine.quitKeyCode || canFinish)
            emit(response.effects)
            return response.swallow

        default:
            return false
        }
    }

    private static func isPlainCommand(_ flags: CGEventFlags) -> Bool {
        flags.intersection([.maskCommand, .maskShift, .maskControl, .maskAlternate, .maskSecondaryFn]) == .maskCommand
    }

    /// 在系统已标注接收进程的位置拦截。应用切换通知可能晚于第一次按键。
    private func eventTarget(_ event: CGEvent) -> HoldMachine.Target? {
        let pid = Int32(exactly: event.getIntegerValueField(.eventTargetUnixProcessID)) ?? 0
        if pid > 0, let front, front.pid == pid { return front }
        let app = pid > 0 ? NSRunningApplication(processIdentifier: pid) : NSWorkspace.shared.frontmostApplication
        guard let app, !app.isTerminated else { return nil }
        return HoldMachine.Target(
            pid: app.processIdentifier, bundleID: app.bundleIdentifier, isSelf: app.processIdentifier == getpid())
    }

    /// 松手也可能先于计时器触发完成，两条路径必须做相同的中断检查。
    private var canFinish: Bool {
        guard machine.isHolding else { return true }
        guard let port, CFMachPortIsValid(port), CGEvent.tapIsEnabled(tap: port) else { return false }
        return wasSecureInput || !IsSecureEventInputEnabled()
    }

    private func emit(_ effects: [HoldMachine.Effect]) {
        for effect in effects {
            switch effect {
            case .began(let hold):
                wasSecureInput = IsSecureEventInputEnabled()
                // 到点后再等一小会儿：如果松手事件正在排队，先让它处理完。
                schedule(after: max(0, hold.end - CACurrentMediaTime())) { tap in
                    tap.schedule(after: 0.008) { $0.finish(hold.token) }
                }
            case .cancelled, .completed:
                cancelTimer()
            case .released:
                break
            }
            onEffect(effect)
        }
    }

    private func finish(_ token: Int) {
        let now = CACurrentMediaTime()
        guard let hold = machine.holding, hold.token == token else { return }
        if now < hold.end {
            schedule(after: hold.end - now) { $0.finish(token) }
            return
        }
        emit(machine.deadline(token: token, isTrustworthy: canFinish, now: now))
    }

    private func schedule(after delay: TimeInterval, _ work: @escaping (EventTap) -> Void) {
        cancelTimer()
        let timer = CFRunLoopTimerCreateWithHandler(
            nil, CFAbsoluteTimeGetCurrent() + delay, 0, 0, 0
        ) { [unowned self] _ in work(self) }
        CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, .commonModes)
        self.timer = timer
    }

    private func cancelTimer() {
        if let timer { CFRunLoopTimerInvalidate(timer) }
        timer = nil
    }
}

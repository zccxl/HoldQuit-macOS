import Foundation

/// 判断一次 ⌘Q 是否有效。所有时间使用同一个单调时钟，单位为秒。
public struct HoldMachine: Sendable {
    public struct Target: Equatable, Sendable {
        public let pid: Int32
        public let bundleID: String?
        public let isSelf: Bool

        public init(pid: Int32, bundleID: String?, isSelf: Bool = false) {
            self.pid = pid
            self.bundleID = bundleID
            self.isSelf = isSelf
        }
    }

    public struct Hold: Equatable, Sendable {
        public let target: Target
        public let start: TimeInterval
        public let duration: TimeInterval
        public let token: Int

        public var end: TimeInterval {
            // 按事件时间戳的纳秒精度相加，避免浮点误差把刚好达标的松手判成提前松手。
            let nanoseconds = 1_000_000_000.0
            return ((start * nanoseconds).rounded() + (duration * nanoseconds).rounded()) / nanoseconds
        }
    }

    public enum CancelReason: Equatable, Sendable {
        case released, interrupted, focusChanged, stopped, otherKey, layoutChanged, excluded
    }

    public enum Effect: Equatable, Sendable {
        case began(Hold)
        case cancelled(Target, CancelReason, held: TimeInterval)
        case completed(Target)
        case released(Target, held: TimeInterval)
    }

    public struct Response: Equatable, Sendable {
        public var swallow: Bool
        public var effects: [Effect]

        public init(swallow: Bool, effects: [Effect] = []) {
            self.swallow = swallow
            self.effects = effects
        }
    }

    public private(set) var quitKeyCode: Int64 = 12
    public private(set) var holding: Hold?
    private var completed: Hold?
    private var lastToken = 0
    /// 已吞下的物理键，取消或换布局后也要吞掉相应的重复和松开。
    private var captured = Set<Int64>()

    public init() {}

    public var isHolding: Bool { holding != nil }

    public mutating func layoutChanged(to code: Int64, now: TimeInterval) -> [Effect] {
        guard code != quitKeyCode else { return [] }
        quitKeyCode = code
        completed = nil
        return cancel(.layoutChanged, now: now)
    }

    public mutating func exclusionsChanged(_ excluded: Set<String>, now: TimeInterval) -> [Effect] {
        guard let id = holding?.target.bundleID, excluded.contains(id) else { return [] }
        return cancel(.excluded, now: now)
    }

    public func isCaptured(_ code: Int64) -> Bool {
        captured.contains(code)
    }

    public mutating func suppressShortcut(code: Int64) {
        captured.insert(code)
    }

    /// target 为 nil 表示明确放行。前台暂时未知时由监听层拦下，等待下一次完整按键。
    public mutating func keyDown(
        isShortcut: Bool, isRepeat: Bool, now: TimeInterval, target: Target?,
        code: Int64 = 12, duration: TimeInterval = 0.3
    ) -> Response {
        if isRepeat, captured.contains(code) { return Response(swallow: true) }
        if !isRepeat { captured.remove(code) }
        guard code == quitKeyCode else {
            return Response(swallow: false, effects: cancel(.otherKey, now: now))
        }

        // 新按下意味着上次可能漏了松手。重复事件永远不能发起下一次退出。
        var effects = cancel(.interrupted, now: now)
        completed = nil
        guard isShortcut, let target else { return Response(swallow: false, effects: effects) }
        captured.insert(code)
        if !isRepeat {
            lastToken += 1
            let hold = Hold(target: target, start: now, duration: duration, token: lastToken)
            holding = hold
            effects.append(.began(hold))
        }
        return Response(swallow: true, effects: effects)
    }

    public mutating func keyUp(now: TimeInterval, code: Int64 = 12, isTrustworthy: Bool = true) -> Response {
        guard captured.remove(code) != nil else { return Response(swallow: false) }
        guard code == quitKeyCode else { return Response(swallow: true) }
        return Response(swallow: true, effects: release(now: now, isTrustworthy: isTrustworthy))
    }

    public mutating func commandReleased(now: TimeInterval, isTrustworthy: Bool = true) -> [Effect] {
        release(now: now, isTrustworthy: isTrustworthy)
    }

    /// 松手和计时器都能先到。实际松手已经达到阈值时，仍然只完成一次。
    private mutating func release(now: TimeInterval, isTrustworthy: Bool) -> [Effect] {
        var effects: [Effect] = []
        if let hold = holding {
            guard isTrustworthy else { return cancel(.interrupted, now: now) }
            guard now >= hold.end else { return cancel(.released, now: now) }
            effects = deadline(token: hold.token, isTrustworthy: true, now: now)
        }
        if let completed {
            effects.append(.released(completed.target, held: max(0, now - completed.start)))
            self.completed = nil
        }
        return effects
    }

    public mutating func deadline(token: Int, isTrustworthy: Bool, now: TimeInterval) -> [Effect] {
        guard let hold = holding, hold.token == token else { return [] }
        guard isTrustworthy else { return cancel(.interrupted, now: now) }
        guard now >= hold.end else { return [] }
        holding = nil
        completed = hold
        return [.completed(hold.target)]
    }

    public mutating func focusChanged(to pid: Int32?, now: TimeInterval) -> [Effect] {
        guard let hold = holding, hold.target.pid != pid else { return [] }
        return cancel(.focusChanged, now: now)
    }

    public mutating func otherKey(now: TimeInterval) -> [Effect] {
        cancel(.otherKey, now: now)
    }

    public mutating func interrupted(now: TimeInterval) -> [Effect] {
        completed = nil
        return cancel(.interrupted, now: now)
    }

    public mutating func stop(now: TimeInterval) -> [Effect] {
        completed = nil
        return cancel(.stopped, now: now)
    }

    private mutating func cancel(_ reason: CancelReason, now: TimeInterval) -> [Effect] {
        guard let hold = holding else { return [] }
        holding = nil
        return [.cancelled(hold.target, reason, held: max(0, now - hold.start))]
    }
}

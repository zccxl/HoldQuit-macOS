import AppKit
import HoldQuitCore

/// 只有当前手势能管理提示。旧请求仍可记录退出结果。
@MainActor
final class QuitController {
    let hud = HUD()
    var onPractice: (TimeInterval, Bool) -> Void = { _, _ in }

    private struct Request {
        let token: Int
        let sentAt: TimeInterval
        let task: Task<Void, Never>
    }

    private let settings: Settings
    private let library: EffectLibrary
    private var watching: [pid_t: Request] = [:]
    private var current: HoldMachine.Hold?
    private var acceptAfter: TimeInterval = 0

    init(settings: Settings, library: EffectLibrary) {
        self.library = library
        self.settings = settings
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let pid = app?.processIdentifier else { return }
            MainActor.assumeIsolated { self?.didTerminate(pid) }
        }
    }

    func interrupt() {
        current = nil
        acceptAfter = CACurrentMediaTime()
        hud.dismiss()
    }

    func preview(_ effect: EffectManifest, appID: String?) {
        current = nil
        hud.apply(style: effect, size: settings.hudSize)
        hud.preview(duration: settings.holdDuration, appID: appID)
    }

    func handle(_ effect: HoldMachine.Effect) {
        switch effect {
        case .began(let hold):
            current = nil
            guard hold.start >= acceptAfter, let app = eligibleApp(hold.target) else {
                hud.dismiss()
                return
            }
            current = hold
            let effect = library.catalog.resolve(
                defaultID: settings.effectID, appID: hold.target.bundleID, assignments: settings.appEffects)
            hud.apply(style: effect, size: settings.hudSize)
            #if DEBUG
            LogFile.shared.write("动画 #\(hold.token) · \(effect.id)")
            #endif
            hud.begin(for: app, duration: hold.duration, startedAt: hold.start)

        case .cancelled(let target, let reason, let held):
            guard let hold = current, hold.target == target else { return }
            current = nil
            let name = NSRunningApplication(processIdentifier: target.pid)?.localizedName ?? target.bundleID ?? tr("应用", "App")
            LogFile.shared.write(
                "#\(hold.token) 取消 \(name)，按了 \(seconds(held))，阈值 \(seconds(hold.duration))，\(describe(reason))")
            if target.isSelf { onPractice(held, false) }
            if reason == .released {
                hud.bounceBack(target.isSelf ? tr("再按久一点试试", "Try holding a little longer") : tr("再按久一点退出“\(name)”", "Hold longer to quit \(name)"))
            } else {
                hud.dismiss()
            }

        case .completed(let target):
            guard let hold = current, hold.target == target else { return }
            guard let app = eligibleApp(target), AppState.isTrusted,
                NSWorkspace.shared.frontmostApplication?.processIdentifier == target.pid
            else {
                current = nil
                LogFile.shared.write("#\(hold.token) 未退出，前台或拦截条件已变化")
                hud.dismiss()
                return
            }
            hud.finish()
            if !target.isSelf { quit(app, hold: hold) }

        case .released(let target, let held):
            if target.isSelf, current?.target == target { onPractice(held, true) }
        }
    }

    private func eligibleApp(_ target: HoldMachine.Target) -> NSRunningApplication? {
        guard settings.isEnabled, let app = NSRunningApplication(processIdentifier: target.pid),
            !app.isTerminated, app.bundleIdentifier == target.bundleID,
            !settings.isExcluded(app.bundleIdentifier) else { return nil }
        return app
    }

    private func quit(_ app: NSRunningApplication, hold: HoldMachine.Hold) {
        let pid = app.processIdentifier
        let name = app.localizedName ?? tr("应用", "App")
        let sentAt = CACurrentMediaTime()
        let prefix = "#\(hold.token) \(name)（进程 \(pid)）"
        guard app.terminate() else {
            LogFile.shared.write("\(prefix) 系统没有接受退出请求")
            hud.show(tr("“\(name)”没能退出", "Couldn’t quit \(name)"), for: app, seconds: 2.5)
            return
        }
        LogFile.shared.write(
            "\(prefix) 请求退出，阈值 \(seconds(hold.duration))，耗时 \(seconds(sentAt - hold.start))")
        watching[pid]?.task.cancel()
        let task = Task { [weak self] in
            defer { self?.stopWatching(pid, token: hold.token) }
            do {
                try await Task.sleep(for: .seconds(2.5))
                guard !Task.isCancelled, !app.isTerminated else { return }
                if !FrontWindow.exists(pid) {
                    LogFile.shared.write("\(prefix) 仍在运行，未发现屏幕上的普通窗口")
                } else if self?.current?.token == hold.token,
                    NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
                    LogFile.shared.write("\(prefix) 仍在前台")
                    self?.hud.show(tr("“\(name)”仍在运行", "\(name) is still running"), for: app, seconds: 2.5)
                }
                // 在提示消失前继续接收终止通知，拒绝退出时也会释放跟踪记录。
                try await Task.sleep(for: .seconds(3))
            } catch { return }
        }
        watching[pid] = Request(token: hold.token, sentAt: sentAt, task: task)
    }

    private func stopWatching(_ pid: pid_t, token: Int) {
        if watching[pid]?.token == token { watching.removeValue(forKey: pid) }
    }

    private func didTerminate(_ pid: pid_t) {
        hud.forget(pid)
        guard let request = watching.removeValue(forKey: pid) else { return }
        request.task.cancel()
        let elapsed = seconds(CACurrentMediaTime() - request.sentAt)
        LogFile.shared.write("#\(request.token) 已退出（进程 \(pid)），请求后 \(elapsed)")
        if current?.token == request.token {
            current = nil
            hud.dismissMessage()
        }
    }

    private func seconds(_ value: TimeInterval) -> String {
        String(format: "%.3f 秒", value)
    }

    private func describe(_ reason: HoldMachine.CancelReason) -> String {
        switch reason {
        case .released: "松早了"
        case .interrupted: "监听中断"
        case .focusChanged: "切换了应用"
        case .stopped: "拦截已停止"
        case .otherKey: "按下其他键"
        case .layoutChanged: "退出键位置改变"
        case .excluded: "已加入例外"
        }
    }
}

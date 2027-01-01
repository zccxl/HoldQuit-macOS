import AppKit

/// 根据当前空间中应用的可见窗口定位提示，不需要屏幕录制权限。
@MainActor
enum FrontWindow {
    static func exists(_ pid: pid_t) -> Bool { bounds(pid) != nil }

    /// 窗口所在的屏幕。`NSScreen.main` 在切换屏幕后会滞后，不能只靠它。
    static func screen(_ pid: pid_t) -> NSScreen? {
        // 只有一块屏幕时不用查窗口列表，这个查询要等窗口服务器答复。
        let screens = NSScreen.screens
        guard screens.count > 1 else { return screens.first }
        guard let rect = bounds(pid, includeFullScreenOverlays: true) else { return nil }
        func overlap(_ screen: NSScreen) -> CGFloat {
            let shared = screen.frame.intersection(rect)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        return screens.filter { overlap($0) > 0 }.max { overlap($0) < overlap($1) }
    }

    private static func bounds(_ pid: pid_t, includeFullScreenOverlays: Bool = false) -> CGRect? {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return nil }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        // 列表从前到后排列。
        for window in list as? [[CFString: Any]] ?? []
        where window[kCGWindowOwnerPID] as? pid_t == pid {
            guard let layer = window[kCGWindowLayer] as? Int,
                let value = window[kCGWindowBounds] as? NSDictionary,
                var rect = CGRect(dictionaryRepresentation: value), !rect.isEmpty,
                window[kCGWindowAlpha] as? Double != 0 else { continue }
            // 窗口列表以主屏左上角为原点，AppKit 以主屏左下角为原点。
            rect.origin.y = primary.frame.maxY - rect.maxY
            if layer == 0 { return rect }
            // 部分播放器把全屏内容放在较高的窗口层。只匹配整屏，跳过悬浮控件。
            if includeFullScreenOverlays, layer > 0, screens.contains(where: { $0.frame == rect }) { return rect }
        }
        return nil
    }
}

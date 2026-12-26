import AppKit

/// 应用最前面的普通窗口。只读位置，不需要屏幕录制权限。
@MainActor
enum FrontWindow {
    static func exists(_ pid: pid_t) -> Bool { bounds(pid) != nil }

    /// 窗口所在的屏幕。`NSScreen.main` 在切换屏幕后会滞后，不能只靠它。
    static func screen(_ pid: pid_t) -> NSScreen? {
        // 窗口列表以主屏左上角为原点，AppKit 以主屏左下角为原点。
        guard var rect = bounds(pid), let primary = NSScreen.screens.first else { return nil }
        rect.origin.y = primary.frame.height - rect.maxY
        func overlap(_ screen: NSScreen) -> CGFloat {
            let shared = screen.frame.intersection(rect)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        return NSScreen.screens.filter { overlap($0) > 0 }.max { overlap($0) < overlap($1) }
    }

    private static func bounds(_ pid: pid_t) -> CGRect? {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        // 列表从前到后排列。
        for window in list as? [[CFString: Any]] ?? []
        where window[kCGWindowOwnerPID] as? pid_t == pid && window[kCGWindowLayer] as? Int == 0 {
            if let value = window[kCGWindowBounds] as? NSDictionary, let rect = CGRect(dictionaryRepresentation: value) {
                return rect
            }
        }
        return nil
    }
}

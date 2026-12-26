import Foundation

/// 日志每行以 `yyyy-MM-dd` 开头，按日期字符串比较即可决定去留。
public enum LogRetention {
    public static func isLegacy(_ text: String) -> Bool {
        text.hasPrefix("[")
    }

    /// 保留 `cutoffDay`（含）之后的行。
    public static func trim(_ text: String, cutoffDay: String) -> String {
        let kept = text.split(separator: "\n").filter { $0.prefix(10) >= cutoffDay }
        return kept.isEmpty ? "" : kept.joined(separator: "\n") + "\n"
    }
}

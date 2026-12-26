import Foundation
import HoldQuitCore

/// ~/Library/Logs/HoldQuit.log，每行带日期，保留 30 天。写入在后台队列完成。
final class LogFile: Sendable {
    static let shared = LogFile()

    private let url: URL
    private let queue = DispatchQueue(label: "HoldQuit.log", qos: .utility)
    @MainActor private var lastCleanupDay: Date?

    private init() {
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "HoldQuit"
        url = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appending(path: "Logs/\(name).log")
    }

    func write(_ message: String) {
        let line = "\(Self.stamp(.now)) \(message)\n"
        queue.async { [url] in
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: Data(line.utf8))
            } else {
                try? Data(line.utf8).write(to: url, options: .withoutOverwriting)
            }
        }
    }

    @MainActor func cleanUp() {
        let today = Calendar.current.startOfDay(for: .now)
        guard today != lastCleanupDay else { return }
        lastCleanupDay = today
        queue.async { [url] in
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
            if LogRetention.isLegacy(text) {
                // 1.0 的日志没有日期，无法按天清理，改名留存。
                let legacy = url.deletingPathExtension().appendingPathExtension("1.0.log")
                try? FileManager.default.moveItem(at: url, to: legacy)
                return
            }
            let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: .now)!
            let trimmed = LogRetention.trim(text, cutoffDay: String(Self.stamp(cutoff).prefix(10)))
            if trimmed != text { try? Data(trimmed.utf8).write(to: url, options: .atomic) }
        }
    }

    private static func stamp(_ date: Date) -> String {
        let c = Calendar(identifier: .gregorian)
            .dateComponents([.year, .month, .day, .hour, .minute, .second, .nanosecond], from: date)
        return String(
            format: "%04d-%02d-%02d %02d:%02d:%02d.%03d",
            c.year!, c.month!, c.day!, c.hour!, c.minute!, c.second!, c.nanosecond! / 1_000_000)
    }
}

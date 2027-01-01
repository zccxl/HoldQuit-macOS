import Foundation

/// 从同一份快照选择默认动画和应用覆盖。包暂时缺失时保留用户保存的 ID。
package struct EffectCatalog: Equatable, Sendable {
    /// 编辑器保留打开时的原文，避免覆盖外部编辑器的新版本。
    package struct Source: Equatable, Sendable {
        package let file: URL
        fileprivate let data: Data
        fileprivate let effect: EffectManifest
    }

    package private(set) var builtins = EffectStyle.allCases.map(EffectManifest.init)
    package private(set) var custom: [EffectManifest] = []
    package private(set) var issues: [String] = []
    private var sources: [String: Source] = [:]
    private static let limit = 128

    package init() {}

    package func source(for id: String) -> Source? { sources[id] }

    package func find(_ id: String) -> EffectManifest? {
        sources[id]?.effect ?? builtins.first { $0.id == id }
    }

    package func resolve(defaultID: String, appID: String?, assignments: [String: String]) -> EffectManifest {
        if let appID, let id = assignments[appID], let effect = find(id) { return effect }
        return find(defaultID) ?? EffectManifest(preset: .shatter)
    }

    package mutating func loadBuiltins(in folder: URL) {
        // 保留原有位置和偏好键，图层组合排在原生预设之后。
        builtins = EffectStyle.allCases.map(EffectManifest.init)
        guard let paths = try? Self.packageFiles(in: folder) else { return }
        let order = ["ember", "orbit", "radar", "eclipse", "rewind", "tide", "iris", "encore"]
        func sortKey(_ file: URL) -> (Int, String) {
            let id = file.deletingLastPathComponent().lastPathComponent
            return (order.firstIndex(of: id) ?? order.count, id)
        }
        for file in paths.sorted(by: { sortKey($0) < sortKey($1) }) {
            guard let effect = try? Self.read(file), effect.id == file.deletingLastPathComponent().lastPathComponent else { continue }
            if let index = builtins.firstIndex(where: { $0.id == effect.id }) {
                builtins[index] = effect
            } else {
                builtins.append(effect)
            }
        }
    }

    package static func read(_ url: URL) throws -> EffectManifest {
        try EffectManifest.decode(contents(of: url))
    }

    private static func checkDirectory(_ url: URL) throws {
        var directory = url
        directory.removeAllCachedResourceValues()
        let info = try directory.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey])
        guard info.isDirectory == true, info.isSymbolicLink != true else {
            throw EffectError(tr("请选择普通文件夹", "Choose a regular folder."))
        }
    }

    private static func packageFiles(in directory: URL) throws -> [URL] {
        try checkDirectory(directory)
        let files = FileManager.default
        let entries = try files.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: .skipsHiddenFiles)
        return entries.compactMap { entry in
            guard let info = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                info.isDirectory == true, info.isSymbolicLink != true else { return nil }
            let file = entry.appending(path: "effect.json", directoryHint: .notDirectory)
            return files.fileExists(atPath: file.path) ? file : nil
        }
    }

    private static func contents(of url: URL) throws -> Data {
        guard url.isFileURL else { throw EffectError(tr("请选择本地 JSON 文件", "Choose a local JSON file.")) }
        try checkDirectory(url.deletingLastPathComponent())
        var file = url
        file.removeAllCachedResourceValues()
        let info = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true else {
            throw EffectError(tr("请选择普通的 JSON 文件", "Choose a regular JSON file."))
        }
        guard (info.fileSize ?? 0) <= EffectManifest.byteLimit else { throw EffectError(tr("动画文件超过 64 KB", "The effect exceeds 64 KB.")) }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        return try handle.read(upToCount: EffectManifest.byteLimit + 1) ?? Data()
    }

    package mutating func reload(from directory: URL) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let previous = Dictionary(uniqueKeysWithValues: sources.values.map { ($0.file, $0) })
            // 有重名时，已经加载的包优先。首次启动按路径排序以获得确定的结果。
            let packages = try Self.packageFiles(in: directory)
                .map { (url: $0, path: $0.path, saved: previous[$0]) }
                .sorted { ($0.saved == nil ? 1 : 0, $0.path) < ($1.saved == nil ? 1 : 0, $1.path) }
            var next: [String: Source] = [:]
            var errors: [String] = []
            let reserved = Set(builtins.map(\.id))
            for (url, _, saved) in packages.prefix(Self.limit) {
                let name = url.deletingLastPathComponent().lastPathComponent
                do {
                    let data = try Self.contents(of: url)
                    let source: Source
                    if let saved, data == saved.data {
                        source = saved
                    } else {
                        source = Source(file: url, data: data, effect: try EffectManifest.decode(data))
                    }
                    let id = source.effect.id
                    guard !reserved.contains(id), next[id] == nil else {
                        throw EffectError(tr("动画 ID \(id) 已存在", "Effect ID \(id) already exists."))
                    }
                    next[id] = source
                } catch {
                    errors.append("\(name) · \(error.localizedDescription)")
                    if let saved, next[saved.effect.id] == nil, !reserved.contains(saved.effect.id) {
                        next[saved.effect.id] = saved
                    }
                }
            }
            if packages.count > Self.limit { errors.append(tr("最多加载 \(Self.limit) 个自定义动画目录", "Only \(Self.limit) custom effect folders can be loaded.")) }
            // 磁盘内容没变时沿用排好的列表。
            if next != sources {
                custom = next.values.map(\.effect).sorted {
                    let order = $0.name.localizedStandardCompare($1.name)
                    return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
                }
                sources = next
            }
            issues = errors
        } catch {
            issues = [error.localizedDescription]
        }
    }

    /// 同一目录内替换文件。新包先写完再移动，观察者只会看到完整的版本。
    package func save(_ effect: EffectManifest, replacing original: Source?, in directory: URL) throws {
        let data = try effect.encoded()
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        if let original {
            guard original.effect.id == effect.id else { throw EffectError(tr("编辑时无法更换动画 ID", "An effect’s ID cannot be changed during editing.")) }
            let file = try checkedSource(original, in: directory)
            try data.write(to: file, options: .atomic)
            return
        }
        guard find(effect.id) == nil else { throw EffectError(tr("动画 ID 已存在，请先复制为新动画", "This ID is taken. Duplicate the effect first.")) }
        guard try Self.packageFiles(in: directory).count < Self.limit else {
            throw EffectError(tr("自定义动画目录已达上限（\(Self.limit) 个），请清理后重试", "You have reached the limit of \(Self.limit) folders. Remove an effect and try again."))
        }
        let pending = directory.appending(path: ".new-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: pending, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: pending) }
        try data.write(to: pending.appending(path: "effect.json"))
        try files.moveItem(at: pending, to: directory.appending(path: effect.id, directoryHint: .isDirectory))
    }

    package func checkedSource(_ original: Source, in directory: URL) throws -> URL {
        try Self.checkDirectory(directory)
        guard sources[original.effect.id] == original,
            (try? Self.contents(of: original.file)) == original.data else {
            throw EffectError(tr("动画文件已发生变动，请重新打开编辑器", "The file has changed. Reopen the editor."))
        }
        return original.file
    }
}

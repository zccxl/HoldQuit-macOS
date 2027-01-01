import AppKit
import CoreServices
import HoldQuitCore
import Observation

@MainActor @Observable
final class EffectLibrary {
    private(set) var catalog = EffectCatalog()
    let directory: URL
    var message: String?
    @ObservationIgnored private let store: EffectStore
    @ObservationIgnored private var watcher: FolderEvents?
    @ObservationIgnored private var refresh: Task<Void, Never>?
    @ObservationIgnored private var revision = 0

    init(directory: URL? = nil) {
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "HoldQuit"
        let root = directory ?? URL.applicationSupportDirectory.appending(path: name + "/Effects", directoryHint: .isDirectory)
        self.directory = root
        store = EffectStore(directory: root)
    }

    func start() {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // 观察父目录也能收到整个 Effects 目录被移动和重新创建的事件。
            watcher = FolderEvents(directory.deletingLastPathComponent()) { [weak self] in
                self?.reload(after: .milliseconds(180))
            }
            if watcher == nil { message = tr("无法监听文件夹变化，请用动画库下方的刷新按钮重新载入。", "Folder monitoring is unavailable. Click Refresh in the library to reload.") }
        } catch {
            message = error.localizedDescription
        }
        reload()
    }

    func reload(after delay: Duration = .zero) {
        refresh?.cancel()
        refresh = Task { [weak self] in
            do { try await Task.sleep(for: delay) } catch { return }
            guard let self else { return }
            publish(await store.load())
        }
    }

    private func publish(_ update: EffectStore.Update) {
        guard update.revision > revision else { return }
        revision = update.revision
        // 内容没变时不通知界面。每次激活设置窗口都会重新载入，省去整页动画卡片的重算。
        if catalog != update.catalog { catalog = update.catalog }
    }

    func save(_ effect: EffectManifest, replacing original: EffectCatalog.Source?) async throws {
        publish(try await store.save(effect, replacing: original))
    }

    func importEffect(from url: URL) async throws -> EffectManifest {
        let (effect, update) = try await store.install(url)
        publish(update)
        return effect
    }

    func remove(_ effect: EffectManifest) async throws {
        publish(try await store.remove(effect))
    }

    func export(_ effect: EffectManifest, to url: URL) async throws {
        var copy = effect
        if catalog.source(for: effect.id) == nil { copy.id = EffectManifest.makeID() }
        try await store.export(copy, to: url)
    }

    nonisolated static var builtinDirectory: URL {
        if let resources = Bundle.main.resourceURL, Bundle.main.bundleURL.pathExtension == "app" {
            return resources.appending(path: "Effects")
        }
        // 从仓库根目录直接运行 SwiftPM 产物。
        return URL(filePath: FileManager.default.currentDirectoryPath).appending(path: "Resources/Effects")
    }
}

/// 将磁盘 I/O 和 JSON 解码串行放在后台，主线程只接收完整快照。
private actor EffectStore {
    struct Update: Sendable {
        let revision: Int
        let catalog: EffectCatalog
    }

    private let directory: URL
    private var catalog = EffectCatalog()
    private var revision = 0

    init(directory: URL) {
        self.directory = directory
    }

    func load() -> Update {
        if revision == 0 { catalog.loadBuiltins(in: EffectLibrary.builtinDirectory) }
        catalog.reload(from: directory)
        revision += 1
        return Update(revision: revision, catalog: catalog)
    }

    func save(_ effect: EffectManifest, replacing original: EffectCatalog.Source?) throws -> Update {
        _ = load()
        try catalog.save(effect, replacing: original, in: directory)
        return load()
    }

    func install(_ url: URL) throws -> (EffectManifest, Update) {
        let info = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard info.isSymbolicLink != true else { throw EffectError(tr("请选择普通的 JSON 文件或文件夹", "Choose a regular JSON file or folder.")) }
        let file = info.isDirectory == true ? url.appending(path: "effect.json") : url
        var effect = try EffectCatalog.read(file)
        _ = load()
        if catalog.find(effect.id) != nil {
            effect = effect.duplicate()
        }
        try catalog.save(effect, replacing: nil, in: directory)
        return (effect, load())
    }

    func remove(_ effect: EffectManifest) throws -> Update {
        guard let source = catalog.source(for: effect.id), catalog.find(effect.id) == effect else {
            throw EffectError(tr("动画已更新，请重新选择", "The effect changed. Select it again."))
        }
        let file = try catalog.checkedSource(source, in: directory)
        try FileManager.default.trashItem(at: file, resultingItemURL: nil)
        // 目录含其他用户文件时 rmdir 会保留它。
        _ = rmdir(file.deletingLastPathComponent().path)
        return load()
    }

    func export(_ effect: EffectManifest, to url: URL) throws {
        try effect.encoded().write(to: url, options: .atomic)
    }
}

/// 一个 FSEvents 流覆盖子文件夹和编辑器原子替换文件的两种保存方式。
private final class FolderEvents {
    private final class Callback: Sendable {
        let changed: @MainActor () -> Void
        init(_ changed: @escaping @MainActor () -> Void) { self.changed = changed }
    }

    private let stream: FSEventStreamRef

    init?(_ folder: URL, changed: @escaping @MainActor () -> Void) {
        let callback = Callback(changed)
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(callback).toOpaque(),
            retain: { ptr in
                _ = Unmanaged<Callback>.fromOpaque(ptr!).retain()
                return ptr
            },
            release: { ptr in Unmanaged<Callback>.fromOpaque(ptr!).release() }, copyDescription: nil)
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents)
        let stream = withExtendedLifetime(callback) {
            FSEventStreamCreate(nil, { _, info, _, _, _, _ in
                guard let info else { return }
                let callback = Unmanaged<Callback>.fromOpaque(info).takeUnretainedValue()
                MainActor.assumeIsolated { callback.changed() }
            }, &context, [folder.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.15, flags)
        }
        guard let stream else { return nil }
        FSEventStreamSetDispatchQueue(stream, .main)
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return nil
        }
        self.stream = stream
    }

    deinit {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}

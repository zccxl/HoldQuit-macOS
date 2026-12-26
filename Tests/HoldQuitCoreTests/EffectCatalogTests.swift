import Foundation
import Testing
@testable import HoldQuitCore

@Suite struct EffectCatalogTests {
    private let directory = FileManager.default.temporaryDirectory
        .appending(path: "HoldQuit-\(UUID().uuidString)", directoryHint: .isDirectory)
    private let files = FileManager.default

    private var resources: URL {
        URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Resources/Effects")
    }

    private func sample(id: String = "test.nova") throws -> EffectManifest {
        var effect = try EffectCatalog.read(resources.appending(path: "orbit/effect.json"))
        effect.id = id
        return effect
    }

    @discardableResult private func place(_ data: Data, in folder: String) throws -> URL {
        let path = directory.appending(path: folder, directoryHint: .isDirectory)
        try files.createDirectory(at: path, withIntermediateDirectories: true)
        let file = path.appending(path: "effect.json")
        try data.write(to: file, options: .atomic)
        return file
    }

    @Test func 所有内置包均可加载并保留旧偏好() throws {
        var catalog = EffectCatalog()
        catalog.loadBuiltins(in: resources)
        let folders = try files.contentsOfDirectory(at: resources, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        #expect(catalog.builtins.count == folders.count)
        for folder in folders {
            let effect = try EffectCatalog.read(folder.appending(path: "effect.json"))
            #expect(effect.id == folder.lastPathComponent)
            #expect(catalog.find(effect.id) == effect)
            #expect(try EffectManifest.decode(effect.encoded()) == effect)
        }
        for (position, style) in EffectStyle.allCases.enumerated() {
            #expect(catalog.builtins[position] == EffectManifest(preset: style))
        }
        #expect(catalog.find("orbit")?.hold.last?.type == .orbits)
        #expect(catalog.find("ember")?.burst.first?.type == .shatter)
    }

    @Test func 内置关键帧模板可设为默认及按应用使用() throws {
        var catalog = EffectCatalog()
        catalog.loadBuiltins(in: resources)
        let templates = ["radar", "eclipse", "rewind", "tide", "iris", "encore"]
        let compositions = catalog.builtins.dropFirst(EffectStyle.allCases.count)
        #expect(compositions.prefix(8).map(\.id) == ["ember", "orbit"] + templates)
        for id in templates {
            let effect = try #require(catalog.find(id))
            #expect(effect.nameZh != nil)
            #expect(effect.hold.contains { $0.tracks?.isEmpty == false })
            #expect(effect.burst.contains { $0.tracks?.isEmpty == false })
            #expect(catalog.source(for: id) == nil)
            #expect(catalog.resolve(defaultID: id, appID: nil, assignments: [:]) == effect)
            #expect(catalog.resolve(defaultID: "orbit", appID: "test.app", assignments: ["test.app": id]) == effect)
            let copy = effect.duplicate()
            #expect(copy.id != id && copy.hold == effect.hold && copy.burst == effect.burst)
        }
    }

    @Test func 新的官方目录自动加入且内置ID保留() throws {
        defer { try? files.removeItem(at: directory) }
        let effect = try sample()
        try place(effect.encoded(), in: effect.id)
        try place(EffectManifest(preset: .hole).encoded(), in: "duplicate")
        var catalog = EffectCatalog()
        catalog.loadBuiltins(in: directory)
        #expect(catalog.find(effect.id) == effect)
        catalog.reload(from: directory)
        #expect(catalog.custom.isEmpty)
        #expect(catalog.issues.count == 2)
    }

    @Test func 拒绝错误版本类型和超限数据() throws {
        let good = try sample().encoded()
        let text = String(decoding: good, as: UTF8.self)
        for invalid in [Data(), Data("{".utf8), Data(repeating: 32, count: 65_537) + good,
            Data(text.replacingOccurrences(of: "orbits", with: "unknown").utf8)] {
            #expect(throws: EffectError.self) { try EffectManifest.decode(invalid) }
        }
        var effect = try sample()
        effect.schemaVersion = 2
        #expect(throws: EffectError.self) { try effect.encoded() }
        effect.schemaVersion = 1
        for id in ["", "a/b", ".hidden", "../escape", "a\\b", "星轨", String(repeating: "a", count: 81)] {
            effect.id = id
            #expect(throws: EffectError.self) { try effect.encoded() }
        }
    }

    @Test func 校验图层参数及阶段() throws {
        let base = try sample()
        func reject(_ change: (inout EffectManifest) -> Void) {
            var invalid = base
            change(&invalid)
            #expect(throws: EffectError.self) { try invalid.validate() }
        }
        reject { $0.name = " \n" }
        reject { $0.color = "#12GG00" }
        reject { $0.burstDuration = 1.51 }
        reject { $0.intensity = .infinity }
        reject { $0.speed = 0 }
        reject { $0.speed = 3.1 }
        reject { $0.burst = [] }
        reject { $0.burst = Array(repeating: .init(.wave), count: 9) }
        reject { $0.hold = [.init(.wave)] }
        reject { $0.hold.append(.init(.shatter)) }
        reject { $0.hold.append(.init(.icon)) }
        reject { $0.hold[0] = .init(.preset) }
        reject { $0.hold[0].style = .dust }
        reject { $0.hold[0].scale = [0.4] }
        reject { $0.hold[0].opacity = [-0.1, 1] }
        reject { $0.hold[1].radius = 1.51 }
        reject { $0.hold[1].width = 0.001 }
        reject { $0.hold[2].count = 13 }
        reject { $0.burst[2].count = 161 }
    }

    @Test func 匹配应用优先再回退到默认和碎裂() throws {
        defer { try? files.removeItem(at: directory) }
        let effect = try sample()
        let file = try place(effect.encoded(), in: "custom")
        var catalog = EffectCatalog()
        let rules = ["example.app": effect.id]
        catalog.reload(from: directory)
        #expect(catalog.resolve(defaultID: "hole", appID: "example.app", assignments: rules) == effect)
        #expect(catalog.resolve(defaultID: "hole", appID: nil, assignments: rules).id == "hole")
        #expect(catalog.resolve(defaultID: "hole", appID: "other.app", assignments: rules).id == "hole")
        try files.removeItem(at: file)
        catalog.reload(from: directory)
        #expect(catalog.resolve(defaultID: "hole", appID: "example.app", assignments: rules).id == "hole")
        #expect(catalog.resolve(defaultID: effect.id, appID: "example.app", assignments: rules).id == "shatter")
        try effect.encoded().write(to: file)
        catalog.reload(from: directory)
        #expect(catalog.resolve(defaultID: "hole", appID: "example.app", assignments: rules) == effect)
    }

    @Test func 热更新损坏时保留最后有效版本且修复后生效() throws {
        defer { try? files.removeItem(at: directory) }
        var effect = try sample()
        let url = try place(effect.encoded(), in: "custom")
        var catalog = EffectCatalog()
        catalog.reload(from: directory)
        for data in [Data("{".utf8), Data(repeating: 0, count: 70_000)] {
            try data.write(to: url, options: .atomic)
            catalog.reload(from: directory)
            #expect(catalog.custom == [effect])
            #expect(catalog.issues.count == 1)
        }
        effect.name = "更新后的名字"
        effect.speed = 1.35
        try effect.encoded().write(to: url, options: .atomic)
        catalog.reload(from: directory)
        #expect(catalog.custom == [effect])
        #expect(catalog.issues.isEmpty)
        try files.removeItem(at: directory)
        catalog.reload(from: directory)
        #expect(catalog.custom.isEmpty)
    }

    @Test func 重复ID保留原包并能独立保存副本() throws {
        defer { try? files.removeItem(at: directory) }
        var catalog = EffectCatalog()
        let effect = try sample()
        try place(effect.encoded(), in: "Z")
        catalog.reload(from: directory)
        var incoming = effect
        incoming.name = "同一 ID 的新动画"
        try place(incoming.encoded(), in: "A")
        catalog.reload(from: directory)
        #expect(catalog.custom == [effect])
        #expect(catalog.issues.count == 1)
        #expect(throws: EffectError.self) { try catalog.save(incoming, replacing: nil, in: directory) }
        let copy = incoming.duplicate()
        try catalog.save(copy, replacing: nil, in: directory)
        catalog.reload(from: directory)
        #expect(catalog.find(copy.id) == copy)
        #expect(catalog.find(effect.id) == effect)
    }

    @Test func 保存和删除前检查原文件避免覆盖外部修改() throws {
        defer { try? files.removeItem(at: directory) }
        var catalog = EffectCatalog()
        var effect = try sample()
        try catalog.save(effect, replacing: nil, in: directory)
        catalog.reload(from: directory)
        let first = try #require(catalog.source(for: effect.id))
        effect.name = "已修改"
        try catalog.save(effect, replacing: first, in: directory)
        catalog.reload(from: directory)
        #expect(catalog.custom == [effect])
        let current = try #require(catalog.source(for: effect.id))
        // 外部只修改空白字符，解码结果相同，但编辑器持有的原文已经过期。
        let external = try effect.encoded() + Data([10])
        try external.write(to: current.file, options: .atomic)
        #expect(throws: EffectError.self) { try catalog.checkedSource(current, in: directory) }
        catalog.reload(from: directory)
        #expect(throws: EffectError.self) { try catalog.save(effect, replacing: current, in: directory) }
        #expect(try Data(contentsOf: current.file) == external)
    }

    @Test func 忽略链接目录并拒绝链接文件() throws {
        defer { try? files.removeItem(at: directory) }
        let file = try place(sample().encoded(), in: ".external")
        let link = directory.appending(path: "linked")
        try files.createSymbolicLink(at: link, withDestinationURL: file.deletingLastPathComponent())
        let fileLink = try place(Data(), in: "fileLink")
        try files.removeItem(at: fileLink)
        try files.createSymbolicLink(at: fileLink, withDestinationURL: file)
        var catalog = EffectCatalog()
        catalog.reload(from: directory)
        #expect(catalog.custom.isEmpty)
        #expect(throws: EffectError.self) { try EffectCatalog.read(fileLink) }
        #expect(throws: EffectError.self) { try EffectCatalog.read(link.appending(path: "effect.json")) }
    }

    @Test func 目录达到上限时拒绝保存以免新包消失() throws {
        defer { try? files.removeItem(at: directory) }
        let effect = try sample()
        let catalog = EffectCatalog()
        for index in 0..<128 { try place(Data(), in: "invalid\(index)") }
        #expect(throws: EffectError.self) { try catalog.save(effect, replacing: nil, in: directory) }
        #expect(!files.fileExists(atPath: directory.appending(path: effect.id).path))
    }
}

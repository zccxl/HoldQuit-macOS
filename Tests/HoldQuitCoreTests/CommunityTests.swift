import Foundation
import Testing
@testable import HoldQuitCore

@Suite struct CommunityTests {
    @Test func languageSelection() {
        #expect(InterfaceLanguage.system.resolved(preferred: ["zh-Hans-US", "en"]) == .zh)
        #expect(InterfaceLanguage.system.resolved(preferred: ["zh_TW"]) == .zh)
        #expect(InterfaceLanguage.system.resolved(preferred: ["en-US", "zh"]) == .en)
        #expect(InterfaceLanguage.system.resolved(preferred: ["fr"]) == .en)
        #expect(InterfaceLanguage.zh.resolved(preferred: ["en"]) == .zh)
        #expect(InterfaceLanguage.en.resolved(preferred: ["zh"]) == .en)
    }

    @Test func onlyStoreItemLinksAreAccepted() throws {
        func parse(_ value: String) throws -> String? {
            let url = try #require(URL(string: value))
            return CommunityCatalog.effectID(from: url, scheme: "holdquit")
        }
        #expect(try parse("holdquit://store/community.aurora") == "community.aurora")
        for link in [
            "holdquit://store/community.", "holdquit://store/charge", "holdquit://store/community.a/../x",
            "holdquit-dev://store/community.a", "holdquit://host/store/community.a",
            "holdquit://store/community.a?url=https://example.com", "holdquit://store/community.a%2Fx",
            "holdquit://store/community.a#extra", "file:///community.a"
        ] {
            #expect(try parse(link) == nil)
        }
    }

    @Test func rejectInvalidCatalogs() throws {
        var effect = EffectManifest(preset: .charge)
        effect.id = "community.demo"
        let json = String(decoding: try effect.encoded(), as: UTF8.self)
        let item = #"{"author":"demo","effect":\#(json)}"#
        let catalog = #"{"version":1,"items":[\#(item)]}"#
        for bad in [
            catalog.replacingOccurrences(of: #""version":1"#, with: #""version":2"#),
            catalog.replacingOccurrences(of: item, with: item + "," + item),
            catalog.replacingOccurrences(of: "community.demo", with: "charge"),
            catalog.replacingOccurrences(of: "community.demo", with: "community.../x"),
            catalog.replacingOccurrences(of: "preset", with: "unknown"),
            catalog.replacingOccurrences(of: #""author":"demo""#, with: #""author":"../other""#)
        ] {
            #expect(throws: EffectError.self) { try CommunityCatalog.decode(Data(bad.utf8)) }
        }
        let oversized = Data(catalog.utf8) + Data(repeating: 32, count: CommunityCatalog.byteLimit)
        #expect(throws: EffectError.self) { try CommunityCatalog.decode(oversized) }
        effect.nameZh = "bad\nname"
        #expect(throws: EffectError.self) { try effect.encoded() }
    }

    @Test func storeEffectsRoundTripWithoutOverwritingLocalEdits() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let folder = root.appending(path: "docs/community")
        let data = try Data(contentsOf: folder.appending(path: "catalog.json"))
        let store = try CommunityCatalog.decode(data)
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var catalog = EffectCatalog()
        for item in store.items {
            for suffix in [".webp", "-still.webp"] {
                #expect(FileManager.default.fileExists(atPath: folder.appending(path: item.id + suffix).path))
            }
            try catalog.save(item.effect, replacing: nil, in: directory)
            catalog.reload(from: directory)
            #expect(catalog.find(item.id) == item.effect)
            let copy = item.effect.duplicate()
            #expect(copy.id != item.id && copy.nameZh == nil)
            var edited = item.effect
            edited.name = "Local"
            edited.nameZh = nil
            try catalog.save(edited, replacing: catalog.source(for: item.id), in: directory)
            catalog.reload(from: directory)
            #expect(throws: EffectError.self) { try catalog.save(item.effect, replacing: nil, in: directory) }
            #expect(catalog.resolve(defaultID: "charge", appID: "example.app",
                assignments: ["example.app": item.id]) == edited)
        }
    }
}

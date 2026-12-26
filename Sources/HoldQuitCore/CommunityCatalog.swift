import Foundation

package struct CommunityCatalog: Decodable, Sendable {
    package struct Item: Decodable, Identifiable, Sendable {
        package let author: String
        package let effect: EffectManifest
        package var id: String { effect.id }
    }

    private let version: Int
    package let items: [Item]
    package static let byteLimit = 512 * 1024

    private static func validID(_ id: String) -> Bool {
        let prefix = "community."
        let slug = id.dropFirst(prefix.count)
        return id.hasPrefix(prefix) && !slug.isEmpty && id.utf8.count <= 80 &&
            slug.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "-") }
    }

    // A link selects a known item. It never supplies a download URL or a path on disk.
    package static func effectID(from url: URL, scheme: String) -> String? {
        let prefix = scheme + "://store/"
        guard url.absoluteString.hasPrefix(prefix) else { return nil }
        let id = String(url.absoluteString.dropFirst(prefix.count))
        return validID(id) ? id : nil
    }

    package static func decode(_ data: Data) throws -> Self {
        let invalid = EffectError(tr("动画商店目录无效", "Invalid store catalog."))
        guard data.count <= byteLimit, let catalog = try? JSONDecoder().decode(Self.self, from: data),
            catalog.version == 1, (1...128).contains(catalog.items.count) else { throw invalid }
        var ids = Set<String>()
        for item in catalog.items {
            guard validID(item.id), ids.insert(item.id).inserted,
                (1...39).contains(item.author.count),
                item.author.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") })
            else { throw invalid }
            try item.effect.validate()
        }
        return catalog
    }
}

import Foundation

/// 动画包只描述绘图。退出阈值、按键和进程由应用管理。
package struct EffectManifest: Codable, Hashable, Identifiable, Sendable {
    package var schemaVersion = 1
    package var id: String
    package var name: String
    package var nameZh: String?

    package var displayName: String {
        if let style = EffectStyle(rawValue: id) { return style.displayName }
        if id == "orbit" { return tr(name, "Orbit") }
        if id == "ember" { return tr(name, "Ember") }
        return tr(nameZh ?? name, name)
    }
    package var color: String?
    package var intensity: Double?
    package var speed: Double?
    package var hold: [Layer]
    package var burstDuration: Double
    package var burst: [Layer]

    package enum Kind: String, CaseIterable, Codable, Sendable {
        case preset, icon, progressRing, segments, progressBar, orbits, wave, sparks, shatter, glow

        package var countRange: ClosedRange<Int>? {
            switch self {
            case .segments: 4...64
            case .orbits: 1...12
            case .wave: 1...6
            case .sparks: 1...160
            default: nil
            }
        }

        package var defaultRadius: Float? {
            switch self {
            case .progressRing, .segments: 0.8
            case .orbits: 0.98
            case .glow: 1.2
            default: nil
            }
        }

        package var defaultWidth: Float? {
            switch self {
            case .progressRing: 0.04
            case .segments: 0.047
            case .progressBar: 0.07
            default: nil
            }
        }

        package var defaultCount: Int {
            switch self {
            case .segments: 32
            case .orbits, .wave: 3
            case .sparks: 48
            default: 1
            }
        }
    }

    package struct Layer: Codable, Hashable, Sendable {
        package var type: Kind
        package var style: EffectStyle?
        package var count: Int?
        package var radius: Float?
        package var width: Float?
        package var scale: [Float]?
        package var opacity: [Float]?
        package var tracks: [Track]?

        package init(_ type: Kind, style: EffectStyle? = nil) {
            self.type = type
            self.style = style
        }

        package var amount: Int { count ?? type.defaultCount }
        package var effectiveRadius: Float { radius ?? type.defaultRadius ?? 0 }
        package var effectiveWidth: Float { width ?? type.defaultWidth ?? 0 }
    }

    package init(preset style: EffectStyle) {
        id = style.rawValue
        name = style.title
        burstDuration = style.burstDuration
        hold = [Layer(.preset, style: style)]
        burst = hold
    }

    package static func makeID() -> String {
        "local." + UUID().uuidString.lowercased()
    }

    package func duplicate() -> Self {
        var copy = self
        copy.id = Self.makeID()
        copy.nameZh = nil
        let suffix = tr(" 副本", " Copy")
        copy.name = String(displayName.prefix(40 - suffix.count)) + suffix
        while copy.name.utf8.count > 200 { copy.name.removeFirst() }
        return copy
    }

    package var tint: SIMD3<Float>? {
        guard let color, color.count == 7, color.first == "#",
            color.dropFirst().allSatisfy(\.isHexDigit),
            let value = UInt32(color.dropFirst(), radix: 16) else { return nil }
        return SIMD3(Float(value >> 16), Float((value >> 8) & 255), Float(value & 255)) / 255
    }

    private var base: EffectStyle? { hold.first { $0.type == .preset }?.style }
    package var highlight: EffectMoment {
        switch id {
        case "eclipse", "iris": .hold(0.65)
        case "tide": .burst(0.2)
        case "encore": .burst(0.63)
        default: base?.highlight ?? .hold(0.78)
        }
    }
    package var previewSize: Float {
        let outerRadius = hold.compactMap { layer in
            layer.track(.radius)?.frames.map(\.value).max() ?? layer.radius
        }.max() ?? 0
        return min(base?.previewSize ?? 34, 43 / max(1, outerRadius + 0.37))
    }
    package var reach: Double {
        let extents = (hold + burst).compactMap { $0.style?.reach }
        return max(extents.max() ?? 0, hold.count + burst.count > extents.count ? 2.2 : 0)
    }

    package static let byteLimit = 64 * 1024
    package static func decode(_ data: Data) throws -> Self {
        guard data.count <= byteLimit else { throw EffectError(tr("动画文件超过 64 KB", "The effect exceeds 64 KB.")) }
        let result: Self
        do {
            result = try JSONDecoder().decode(Self.self, from: data)
        } catch {
            throw EffectError(tr("请检查 JSON 格式、必填字段和图层类型", "Check the JSON syntax, required fields and layer types."))
        }
        try result.validate()
        return result
    }

    package func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(self) + Data([10])
        // Dense timelines can fit the file limit once indentation is removed.
        if data.count > Self.byteLimit {
            encoder.outputFormatting.remove(.prettyPrinted)
            data = try encoder.encode(self) + Data([10])
        }
        guard data.count <= Self.byteLimit else {
            throw EffectError(tr("动画文件超过 64 KB", "The effect exceeds 64 KB."))
        }
        return data
    }

    private static func validName(_ name: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            name.count <= 40 && name.utf8.count <= 200 &&
            name.rangeOfCharacter(from: .controlCharacters) == nil
    }

    package func validate() throws {
        guard schemaVersion == 1 else { throw EffectError(tr("仅支持格式版本 1", "Only schema version 1 is supported.")) }
        let validID = id.utf8.count <= 80 && id.first?.isLetter == true && id.allSatisfy {
            $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0))
        }
        guard validID else { throw EffectError(tr("ID 请用英文字母开头，可含数字、点、下划线和短横线，最多 80 个字符", "Use up to 80 ASCII letters, digits, dots, underscores or hyphens for the ID. Start with a letter.")) }
        guard Self.validName(name), nameZh.map(Self.validName) ?? true else { throw EffectError(tr("请使用 1 到 40 个字符的单行动画名称", "Enter a single-line name of 1–40 characters.")) }
        guard color == nil || tint != nil else { throw EffectError(tr("颜色格式应为 #RRGGBB", "Use a #RRGGBB color.")) }
        guard (0.1...1.5).contains(burstDuration), (0...2).contains(intensity ?? 1) else {
            throw EffectError(tr("收尾时长应为 0.1 到 1.5 秒，光效强度应为 0 到 2", "Set finish duration to 0.1–1.5 seconds and glow to 0–2."))
        }
        guard (0.25...3).contains(speed ?? 1) else { throw EffectError(tr("动效速度应为 0.25 到 3", "Set speed to 0.25–3.")) }
        try validate(hold, holding: true)
        try validate(burst, holding: false)
    }

    private func validate(_ layers: [Layer], holding: Bool) throws {
        guard (1...8).contains(layers.count) else { throw EffectError(tr("每个阶段需要 1 到 8 个图层", "Each phase needs 1–8 layers.")) }
        let bodies = layers.filter { [.icon, .shatter, .preset].contains($0.type) }
        guard bodies.count <= 1, !holding || bodies.count == 1 else {
            throw EffectError(tr("按住阶段需要一个图标或预设，每个阶段最多一个主体", "Hold needs an icon or preset. Use only one main subject per phase."))
        }
        for layer in layers {
            try layer.validateTracks()
            guard (layer.type == .preset) == (layer.style != nil) else {
                throw EffectError(tr("仅预设图层需要指定内置样式", "Specify a style for presets only."))
            }
            if holding && [.wave, .shatter].contains(layer.type) {
                throw EffectError(tr("波纹和碎裂仅用于按满阶段", "Waves and shatter are only available in Finish."))
            }
            if let count = layer.count, layer.type.countRange?.contains(count) != true {
                throw EffectError(tr("\(layer.type.rawValue) 数量设置无效", "Invalid count for \(layer.type.rawValue)."))
            }
            if let radius = layer.radius {
                guard layer.type.defaultRadius != nil, (0.1...1.5).contains(radius)
                else { throw EffectError(tr("半径设置无效", "Invalid radius.")) }
            }
            if let width = layer.width {
                guard layer.type.defaultWidth != nil, (0.005...0.25).contains(width)
                else { throw EffectError(tr("线宽设置无效", "Invalid line width.")) }
            }
            for (values, upper) in [(layer.scale, Float(1.5)), (layer.opacity, Float(1))] {
                if let values {
                    guard layer.type == .icon, values.count == 2, values.allSatisfy({ (0...upper).contains($0) })
                    else { throw EffectError(tr("图标的缩放和透明度需要给出起点与终点", "Provide valid start and end values for icon scale and opacity.")) }
                }
            }
        }
    }
}

package struct EffectError: LocalizedError, Sendable {
    private let message: String
    package init(_ message: String) { self.message = message }
    package var errorDescription: String? { message }
}

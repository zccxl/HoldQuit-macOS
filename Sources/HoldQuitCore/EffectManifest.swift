import Foundation

/// 动画包只描述绘图。退出阈值、按键和进程由应用管理。
package struct EffectManifest: Codable, Hashable, Identifiable, Sendable {
    package var schemaVersion = 1
    package var id: String
    package var name: String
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
        copy.name = String(name.prefix(37)) + " 副本"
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
    package var highlight: EffectMoment { base?.highlight ?? .hold(0.78) }
    package var previewSize: Float {
        let outerRadius = hold.compactMap(\.radius).max() ?? 0
        return min(base?.previewSize ?? 34, 43 / max(1, outerRadius + 0.37))
    }
    package var reach: Double {
        let extents = (hold + burst).compactMap { $0.style?.reach }
        return max(extents.max() ?? 0, hold.count + burst.count > extents.count ? 2.2 : 0)
    }

    package static let byteLimit = 64 * 1024
    package static func decode(_ data: Data) throws -> Self {
        guard data.count <= byteLimit else { throw EffectError("动画文件超过 64 KB") }
        let result: Self
        do {
            result = try JSONDecoder().decode(Self.self, from: data)
        } catch {
            throw EffectError("请检查 JSON 格式、必填字段和图层类型")
        }
        try result.validate()
        return result
    }

    package func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self) + Data([10])
    }

    package func validate() throws {
        guard schemaVersion == 1 else { throw EffectError("仅支持格式版本 1") }
        let validID = id.utf8.count <= 80 && id.first?.isLetter == true && id.allSatisfy {
            $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0))
        }
        guard validID else { throw EffectError("ID 请用英文字母开头，可含数字、点、下划线和短横线，最多 80 个字符") }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            name.count <= 40, name.utf8.count <= 200,
            name.rangeOfCharacter(from: .controlCharacters) == nil
        else { throw EffectError("请使用 1 到 40 个字符的单行动画名称") }
        guard color == nil || tint != nil else { throw EffectError("颜色格式应为 #RRGGBB") }
        guard (0.1...1.5).contains(burstDuration), (0...2).contains(intensity ?? 1) else {
            throw EffectError("收尾时长应为 0.1 到 1.5 秒，光效强度应为 0 到 2")
        }
        guard (0.25...3).contains(speed ?? 1) else { throw EffectError("动效速度应为 0.25 到 3") }
        try validate(hold, holding: true)
        try validate(burst, holding: false)
    }

    private func validate(_ layers: [Layer], holding: Bool) throws {
        guard (1...8).contains(layers.count) else { throw EffectError("每个阶段需要 1 到 8 个图层") }
        let bodies = layers.filter { [.icon, .shatter, .preset].contains($0.type) }
        guard bodies.count <= 1, !holding || bodies.count == 1 else {
            throw EffectError("按住阶段需要一个图标或预设，每个阶段最多一个主体")
        }
        for layer in layers {
            guard (layer.type == .preset) == (layer.style != nil) else {
                throw EffectError("仅预设图层需要指定内置样式")
            }
            if holding && [.wave, .shatter].contains(layer.type) {
                throw EffectError("波纹和碎裂仅用于按满阶段")
            }
            if let count = layer.count, layer.type.countRange?.contains(count) != true {
                throw EffectError("\(layer.type.rawValue) 数量设置无效")
            }
            if let radius = layer.radius {
                guard layer.type.defaultRadius != nil, (0.1...1.5).contains(radius)
                else { throw EffectError("半径设置无效") }
            }
            if let width = layer.width {
                guard layer.type.defaultWidth != nil, (0.005...0.25).contains(width)
                else { throw EffectError("线宽设置无效") }
            }
            for (values, upper) in [(layer.scale, Float(1.5)), (layer.opacity, Float(1))] {
                if let values {
                    guard layer.type == .icon, values.count == 2, values.allSatisfy({ (0...upper).contains($0) })
                    else { throw EffectError("图标的缩放和透明度需要给出起点与终点") }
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

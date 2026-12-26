import Foundation
import HoldQuitCore
import Observation

enum HUDSize: String, CaseIterable, Identifiable {
    case small, medium, large

    var id: Self { self }
    var title: String {
        switch self {
        case .small: tr("小", "Small")
        case .medium: tr("中", "Medium")
        case .large: tr("大", "Large")
        }
    }
    var scale: CGFloat {
        switch self {
        case .small: 0.75
        case .medium: 1
        case .large: 1.35
        }
    }
}

/// 沿用旧版的键名，已有的例外应用等设置会保留。
@MainActor @Observable
final class Settings {
    static let durationRange = 0.2...1.0

    var language: InterfaceLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: InterfaceLanguage.key)
            onLanguageChange()
        }
    }
    @ObservationIgnored var onLanguageChange: () -> Void = {}
    var isEnabled: Bool { didSet { save(isEnabled, "enabled") } }
    var holdDuration: Double { didSet { save(holdDuration, "holdDuration") } }
    private(set) var excluded: [String] { didSet { save(excluded, "excludedBundleIDs") } }
    var effectID: String { didSet { save(effectID, "effectStyle") } }
    private(set) var appEffects: [String: String] { didSet { save(appEffects, "appEffects") } }
    var hudSize: HUDSize { didSet { save(hudSize.rawValue, "hudSize") } }

    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Self.key("enabled"): true,
            Self.key("holdDuration"): 0.3,
            Self.key("excludedBundleIDs"): ["com.apple.finder"],
            Self.key("effectStyle"): EffectStyle.shatter.rawValue,
            Self.key("hudSize"): HUDSize.medium.rawValue,
        ])
        // 从 1.0 升级时改用新的默认时长。
        if defaults.integer(forKey: Self.key("settingsVersion")) < 2 {
            defaults.set(0.3, forKey: Self.key("holdDuration"))
            defaults.set(2, forKey: Self.key("settingsVersion"))
        }

        language = defaults.string(forKey: InterfaceLanguage.key).flatMap(InterfaceLanguage.init) ?? .system
        isEnabled = defaults.bool(forKey: Self.key("enabled"))
        let duration = defaults.double(forKey: Self.key("holdDuration"))
        holdDuration = duration.isFinite ? min(max(duration, Self.durationRange.lowerBound), Self.durationRange.upperBound) : 0.3
        let stored = defaults.stringArray(forKey: Self.key("excludedBundleIDs")) ?? []
        var seen = Set<String>()
        let valid = stored.filter { Self.canExclude($0) && seen.insert($0).inserted }
        excluded = valid
        if valid != stored { defaults.set(valid, forKey: Self.key("excludedBundleIDs")) }
        effectID = defaults.string(forKey: Self.key("effectStyle")) ?? EffectStyle.shatter.rawValue
        let saved = defaults.dictionary(forKey: Self.key("appEffects")) as? [String: String] ?? [:]
        appEffects = saved.filter { Self.canExclude($0.key) && !$0.value.isEmpty }
        hudSize = defaults.string(forKey: Self.key("hudSize")).flatMap(HUDSize.init) ?? .medium
    }

    static func canExclude(_ id: String) -> Bool {
        !id.isEmpty && id != Bundle.main.bundleIdentifier
    }

    func isExcluded(_ id: String?) -> Bool {
        id.map(excluded.contains) ?? false
    }

    func exclude(_ bundleID: String) {
        if Self.canExclude(bundleID), !excluded.contains(bundleID) { excluded.append(bundleID) }
    }

    func include(_ bundleID: String) {
        excluded.removeAll { $0 == bundleID }
    }

    func assign(_ effectID: String?, to bundleID: String) {
        guard Self.canExclude(bundleID) else { return }
        appEffects[bundleID] = effectID
    }

    func forgetEffect(_ id: String) {
        if effectID == id { effectID = EffectStyle.shatter.rawValue }
        appEffects = appEffects.filter { $0.value != id }
    }

    private func save(_ value: Any, _ name: String) {
        defaults.set(value, forKey: Self.key(name))
        // 绘图配置在下一次按下时读取，只有拦截条件的改变需要通知监听线程。
        if name == "enabled" || name == "holdDuration" || name == "excludedBundleIDs" {
            onChange()
        }
    }

    private static func key(_ name: String) -> String { "HoldQuit.\(name)" }
}

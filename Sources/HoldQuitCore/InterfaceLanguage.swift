import Foundation

package enum InterfaceLanguage: String, CaseIterable, Sendable {
    case system, en, zh

    package static let key = "HoldQuit.language"

    package func resolved(preferred: [String]) -> Self {
        guard self == .system else { return self }
        let first = preferred.first?.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first
        return first == "zh" ? .zh : .en
    }

    package static var current: Self {
        let choice = UserDefaults.standard.string(forKey: key).flatMap(Self.init) ?? .system
        return choice.resolved(preferred: Locale.preferredLanguages)
    }
}

// Also used by validation and file operations running outside the main actor.
package func tr(_ chinese: String, _ english: String) -> String {
    InterfaceLanguage.current == .zh ? chinese : english
}

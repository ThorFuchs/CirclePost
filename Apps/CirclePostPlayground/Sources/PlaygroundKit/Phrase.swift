import Foundation

/// The languages of the interface.
public enum Language: String, Sendable, CaseIterable {
    case english = "en"
    case german = "de"

    /// The first supported language of `preferences`, else English.
    public static func preferred(_ preferences: [String] = Locale.preferredLanguages) -> Language {
        for tag in preferences {
            if let language = Language(rawValue: String(tag.prefix(2)).lowercased()) { return language }
        }
        return .english
    }

    /// For dates and numbers, always with 24 hours like the log.
    public var locale: Locale { Locale(identifier: self == .german ? "de_DE" : "en_GB") }

    /// The text for this language: `language("Send", de: "Senden")`.
    public func callAsFunction(_ english: String, de german: String) -> String {
        Phrase(english, de: german).text(self)
    }
}

/// One sentence or label in every language of the interface. Both texts stand
/// side by side in the code, so none can be missing.
public struct Phrase: Sendable, Hashable {
    public let english: String
    public let german: String

    public init(_ english: String, de german: String) {
        self.english = english
        self.german = german
    }

    public func text(_ language: Language) -> String {
        switch language {
        case .english: english
        case .german: german
        }
    }
}

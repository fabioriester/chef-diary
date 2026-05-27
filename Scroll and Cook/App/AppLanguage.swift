//
//  AppLanguage.swift
//  Scroll and Cook
//

import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case german = "de"
    case english = "en"
    case spanish = "es"
    case italian = "it"
    case french = "fr"

    var id: String { rawValue }

    var locale: Locale { Locale(identifier: rawValue) }

    /// Eigenname in der jeweiligen Sprache (unabhängig von der UI-Sprache).
    var nativeName: String {
        switch self {
        case .german: return "Deutsch"
        case .english: return "English"
        case .spanish: return "Español"
        case .italian: return "Italiano"
        case .french: return "Français"
        }
    }

    static func from(code: String) -> AppLanguage? {
        AppLanguage(rawValue: code)
    }
}

enum LanguageFlags {
    static let selectedCode = "scrollandcook.language.code.v1"
}

enum SubscriptionFlags {
    #if DEBUG
    static let debugSkipPaywall = "scrollandcook.debug.skipPaywall"
    #endif
}

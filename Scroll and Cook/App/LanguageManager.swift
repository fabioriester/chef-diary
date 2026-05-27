//
//  LanguageManager.swift
//  Scroll and Cook
//

import Combine
import Foundation
import SwiftUI

@MainActor
final class LanguageManager: ObservableObject {
    @Published var selectedLanguageCode: String {
        didSet {
            UserDefaults.standard.set(selectedLanguageCode, forKey: LanguageFlags.selectedCode)
        }
    }

    init() {
        selectedLanguageCode = UserDefaults.standard.string(forKey: LanguageFlags.selectedCode) ?? ""
    }

    var hasSelectedLanguage: Bool {
        !selectedLanguageCode.isEmpty && AppLanguage.from(code: selectedLanguageCode) != nil
    }

    var currentLanguage: AppLanguage {
        AppLanguage.from(code: selectedLanguageCode) ?? .german
    }

    var locale: Locale { currentLanguage.locale }

    func select(_ language: AppLanguage) {
        selectedLanguageCode = language.rawValue
    }

    func localized(_ key: String.LocalizationValue) -> String {
        AppLocalization.string(key, locale: locale)
    }

    func localized(_ key: String.LocalizationValue, _ args: CVarArg...) -> String {
        AppLocalization.format(key, locale: locale, arguments: args)
    }
}

// MARK: - Shared localization for services & non-SwiftUI code

enum AppLocalization {
    static var locale: Locale {
        let code = UserDefaults.standard.string(forKey: LanguageFlags.selectedCode) ?? AppLanguage.german.rawValue
        return Locale(identifier: code)
    }

    static func bundle(for locale: Locale) -> Bundle {
        let code = locale.language.languageCode?.identifier ?? locale.identifier
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return .main
    }

    static func string(_ key: String.LocalizationValue, locale: Locale? = nil) -> String {
        let resolvedLocale = locale ?? self.locale
        return String(
            localized: key,
            bundle: bundle(for: resolvedLocale),
            locale: resolvedLocale
        )
    }

    static func format(_ key: String.LocalizationValue, locale: Locale? = nil, _ args: CVarArg...) -> String {
        format(key, locale: locale, arguments: args)
    }

    static func format(_ key: String.LocalizationValue, locale: Locale? = nil, arguments args: [CVarArg]) -> String {
        let resolvedLocale = locale ?? self.locale
        let format = String(
            localized: key,
            bundle: bundle(for: resolvedLocale),
            locale: resolvedLocale
        )
        return String(format: format, locale: resolvedLocale, arguments: args)
    }
}

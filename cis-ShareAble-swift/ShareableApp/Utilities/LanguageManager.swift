import SwiftUI
import Combine

/// Languages the app ships translations for (see Localizable.xcstrings).
enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case traditionalChinese = "zh-Hant"

    var id: String { rawValue }

    /// Always shown in its own language, so people can find theirs
    /// regardless of what the UI is currently set to.
    var nativeName: String {
        switch self {
        case .english: return "English"
        case .traditionalChinese: return "繁體中文"
        }
    }

    var locale: Locale { Locale(identifier: rawValue) }
}

/// Holds the user's chosen in-app language.
///
/// How the choice reaches the UI, without restarting the app:
/// - SwiftUI `Text("…")`, `Button("…")`, etc. look strings up using the
///   `\.locale` environment value, which ShareableApp sets from `language`.
/// - Strings built in code (errors, category names, titles) use
///   `String(appLocalized:)`, which resolves against the same locale.
///
/// (An earlier version swapped the class of `Bundle.main` at runtime to
/// redirect lookups. That is fragile, didn't affect `String(localized:)`
/// — which is why category names stayed in English — and was the likely
/// cause of the crash on first language selection. It has been removed.)
@MainActor
final class LanguageManager: ObservableObject {
    static let shared = LanguageManager()

    nonisolated private static let languageKey = "appLanguage"
    nonisolated private static let hasChosenKey = "hasChosenLanguage"

    @Published private(set) var language: AppLanguage
    /// False until the user has picked a language on the first-login screen.
    @Published private(set) var hasChosenLanguage: Bool

    private init() {
        language = Self.storedOrDeviceLanguage()
        hasChosenLanguage = UserDefaults.standard.bool(forKey: Self.hasChosenKey)
    }

    func select(_ newLanguage: AppLanguage) {
        let defaults = UserDefaults.standard
        defaults.set(newLanguage.rawValue, forKey: Self.languageKey)
        defaults.set(true, forKey: Self.hasChosenKey)
        // From the next launch, system-provided UI (share sheets, photo
        // picker, etc.) will match the chosen language too.
        defaults.set([newLanguage.rawValue], forKey: "AppleLanguages")
        language = newLanguage
        hasChosenLanguage = true
    }

    /// Thread-safe read of the current choice, for code outside SwiftUI.
    nonisolated static var currentLocale: Locale {
        storedOrDeviceLanguage().locale
    }

    nonisolated private static func storedOrDeviceLanguage() -> AppLanguage {
        if let saved = UserDefaults.standard.string(forKey: languageKey),
           let language = AppLanguage(rawValue: saved) {
            return language
        }
        // Before the user picks, follow the device language.
        let preferred = Locale.preferredLanguages.first ?? "en"
        let isTraditionalChinese = ["zh-Hant", "zh-HK", "zh-TW", "zh-MO"].contains { preferred.hasPrefix($0) }
        return isTraditionalChinese ? .traditionalChinese : .english
    }
}

extension String {
    /// Like `String(localized:)`, but in the user's in-app language rather
    /// than the device language.
    init(appLocalized resource: LocalizedStringResource) {
        var resource = resource
        resource.locale = LanguageManager.currentLocale
        self.init(localized: resource)
    }
}

import Foundation

/// Supported UI & transit data language modes.
public enum AppLanguageMode: String, Codable, CaseIterable, Sendable {
    case system
    case english
    case traditionalChinese
}

/// Observable language preference persisted in `UserDefaults` so tapping `中 / EN`
/// updates every SwiftUI view immediately.
@MainActor
public final class LanguageSettings: ObservableObject {
    public static let shared = LanguageSettings()

    @Published public var mode: AppLanguageMode {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: Self.storageKey)
        }
    }

    nonisolated private static let storageKey = "hkbus.appLanguageMode"

    public init() {
        if let raw = UserDefaults.standard.string(forKey: Self.storageKey),
           let saved = AppLanguageMode(rawValue: raw) {
            self.mode = saved
        } else {
            self.mode = .system
        }
    }

    public func toggle() {
        mode = LocalizationHelper.isTraditionalChinese ? .english : .traditionalChinese
    }

    nonisolated public static var currentMode: AppLanguageMode {
        if let raw = UserDefaults.standard.string(forKey: storageKey),
           let saved = AppLanguageMode(rawValue: raw) {
            return saved
        }
        return .system
    }
}

/// Resolves Traditional Chinese vs. English based on user override or system preferred languages,
/// falling back to English for all other locales.
public enum LocalizationHelper {
    /// Returns `true` when Traditional Chinese is active (either via in-app toggle or system locale).
    public static var isTraditionalChinese: Bool {
        switch LanguageSettings.currentMode {
        case .traditionalChinese:
            return true
        case .english:
            return false
        case .system:
            guard let preferred = Locale.preferredLanguages.first?.lowercased() else {
                return false
            }
            return preferred.hasPrefix("zh-hant")
                || preferred.hasPrefix("zh-hk")
                || preferred.hasPrefix("zh-tw")
                || preferred.hasPrefix("zh-mo")
        }
    }

    /// Convenience helper for inline localized UI strings.
    public static func text(en: String, tc: String) -> String {
        isTraditionalChinese ? tc : en
    }

    /// Formats a distance in meters into a human-readable string (`320 m` / `1.4 km`).
    public static func formatDistance(_ meters: Double) -> String {
        if meters < 1000 {
            let rounded = Int(meters.rounded())
            return isTraditionalChinese ? "\(rounded) 米" : "\(rounded) m"
        } else {
            let km = meters / 1000.0
            return isTraditionalChinese
                ? String(format: "%.1f 公里", km)
                : String(format: "%.1f km", km)
        }
    }
}

import Foundation
import SwiftUI

/// UserDefaults anahtarları (SwiftUI tarafında @AppStorage ile kullanılır).
enum SettingsKey {
    static let theme = "settings.theme"
    static let restNotifications = "settings.restNotifications"
    static let keepScreenAwake = "settings.keepScreenAwake"
    static let autoStartRest = "settings.autoStartRest"
    static let warmupRestSeconds = "settings.warmupRestSeconds"
    static let showRIR = "settings.showRIR"
    static func increment(_ eq: Equipment) -> String { "settings.increment.\(eq.rawValue)" }
}

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "Sistem"
        case .light: return "Açık"
        case .dark: return "Koyu"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AppSettings {
    static var defaults: UserDefaults { .standard }

    static func registerDefaults() {
        var values: [String: Any] = [
            SettingsKey.theme: AppTheme.system.rawValue,
            SettingsKey.restNotifications: true,
            SettingsKey.keepScreenAwake: true,
            SettingsKey.autoStartRest: true,
            SettingsKey.warmupRestSeconds: 60,
            SettingsKey.showRIR: true,
        ]
        for eq in Equipment.allCases { values[SettingsKey.increment(eq)] = eq.defaultIncrement }
        defaults.register(defaults: values)
    }

    static func increment(for eq: Equipment) -> Double {
        let v = defaults.double(forKey: SettingsKey.increment(eq))
        return v > 0 ? v : eq.defaultIncrement
    }

    static var restNotifications: Bool { defaults.bool(forKey: SettingsKey.restNotifications) }
    static var autoStartRest: Bool { defaults.bool(forKey: SettingsKey.autoStartRest) }
    static var warmupRestSeconds: Int { defaults.integer(forKey: SettingsKey.warmupRestSeconds) }
}

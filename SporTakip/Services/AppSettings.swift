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
    /// Gösterim/giriş birimi (veritabanı her zaman kg)
    static let weightUnit = "settings.weightUnit"
    /// İsteğe bağlı set başlatma (gerçek set ve dinlenme süresi ölçümü)
    static let trackSetStart = "settings.trackSetStart"
    /// Kilit ekranında dinlenme sayacı (Live Activity)
    static let liveActivities = "settings.liveActivities"
    /// ChatGPT dışa aktarımına aktivite/enerji (sağlık) verisi eklensin mi – varsayılan kapalı
    static let exportActivity = "settings.exportActivity"

    /// Artış adımı – birime göre ayrı saklanır (değer o birimdedir)
    static func increment(_ eq: Equipment, unit: WeightUnit) -> String {
        unit == .kg ? "settings.increment.\(eq.rawValue)" : "settings.increment.\(unit.rawValue).\(eq.rawValue)"
    }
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
            SettingsKey.weightUnit: WeightUnit.kg.rawValue,
            SettingsKey.trackSetStart: false,
            SettingsKey.liveActivities: true,
        ]
        for eq in Equipment.allCases {
            for unit in WeightUnit.allCases { values[SettingsKey.increment(eq, unit: unit)] = unit.defaultIncrement(for: eq) }
        }
        defaults.register(defaults: values)
    }

    static var unit: WeightUnit { WeightUnit(rawValue: defaults.string(forKey: SettingsKey.weightUnit) ?? "kg") ?? .kg }

    /// Ekipman için varsayılan artış adımı, **kg** cinsinden (seçili birimdeki ayar kg'a çevrilir).
    static func increment(for eq: Equipment) -> Double {
        let u = unit
        let v = defaults.double(forKey: SettingsKey.increment(eq, unit: u))
        return u.toKg(v > 0 ? v : u.defaultIncrement(for: eq))
    }

    static var restNotifications: Bool { defaults.bool(forKey: SettingsKey.restNotifications) }
    static var autoStartRest: Bool { defaults.bool(forKey: SettingsKey.autoStartRest) }
    static var warmupRestSeconds: Int { defaults.integer(forKey: SettingsKey.warmupRestSeconds) }
    static var trackSetStart: Bool { defaults.bool(forKey: SettingsKey.trackSetStart) }
    static var liveActivities: Bool { defaults.bool(forKey: SettingsKey.liveActivities) }
}

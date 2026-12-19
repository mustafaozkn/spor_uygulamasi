import Foundation

/// Hareketin ekipman tipi. Ağırlık geçmişi exercise_id bazında tutulduğu için
/// dambıl, makine ve barbell varyasyonları farklı exercise_id ile ayrı kalır;
/// ekipman bilgisi ağırlık artış miktarını ve hacim hesabını belirler.
public enum Equipment: String, CaseIterable, Codable, Identifiable {
    case barbell
    case dumbbell
    case machine
    case cable
    case smithMachine = "smith_machine"
    case kettlebell
    case bodyweight
    case band
    case other

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .barbell: return "Barbell"
        case .dumbbell: return "Dambıl"
        case .machine: return "Makine"
        case .cable: return "Kablo"
        case .smithMachine: return "Smith Machine"
        case .kettlebell: return "Kettlebell"
        case .bodyweight: return "Vücut ağırlığı"
        case .band: return "Lastik"
        case .other: return "Diğer"
        }
    }

    /// Kaldırılan ağırlık hacmi (kg × tekrar) anlamlı mı?
    public var countsTowardVolume: Bool {
        switch self {
        case .bodyweight, .band: return false
        default: return true
        }
    }

    /// Varsayılan ağırlık artış adımı (kg).
    public var defaultIncrement: Double {
        switch self {
        case .barbell, .smithMachine: return 2.5
        case .dumbbell, .kettlebell: return 2.0
        case .machine, .cable: return 2.5
        case .bodyweight, .band, .other: return 2.5
        }
    }

    /// JSON'da açıkça verilmemişse exercise_id içinden ekipmanı tahmin eder.
    public static func infer(fromExerciseId id: String) -> Equipment {
        let s = id.lowercased()
        let rules: [(String, Equipment)] = [
            ("smith", .smithMachine),
            ("dumbbell", .dumbbell), ("db_", .dumbbell),
            ("barbell", .barbell), ("bb_", .barbell), ("ez_bar", .barbell),
            ("kettlebell", .kettlebell), ("kb_", .kettlebell),
            ("cable", .cable), ("pushdown", .cable), ("pulldown", .cable), ("face_pull", .cable),
            ("machine", .machine), ("leg_press", .machine), ("leg_curl", .machine),
            ("leg_extension", .machine), ("pec_deck", .machine), ("hack_squat", .machine),
            ("band", .band),
            ("bodyweight", .bodyweight), ("push_up", .bodyweight), ("pull_up", .bodyweight),
            ("chin_up", .bodyweight), ("dip", .bodyweight), ("plank", .bodyweight),
        ]
        for (needle, eq) in rules where s.contains(needle) { return eq }
        return .other
    }

    public static func parse(_ raw: String?) -> Equipment? {
        guard let raw = raw?.trimmingCharacters(in: .whitespaces).lowercased(), !raw.isEmpty else { return nil }
        if let e = Equipment(rawValue: raw) { return e }
        switch raw {
        case "smith", "smithmachine", "smith machine": return .smithMachine
        case "db", "dumbbells": return .dumbbell
        case "bb": return .barbell
        case "bw", "body_weight", "body weight": return .bodyweight
        case "kb": return .kettlebell
        default: return nil
        }
    }
}

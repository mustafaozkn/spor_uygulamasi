import Foundation

/// Hareket için basit görsel: hareket kimliği, kas grubu ve ekipmandan SF Symbol figürü ve renk seçer.
/// İnternet gerektirmez; kullanıcı isterse harekete kendi fotoğrafını ekleyebilir (Exercise.imageData).
public enum ExerciseIllustration {
    public enum Tint: String, Equatable {
        case red, orange, yellow, green, mint, teal, blue, indigo, purple, pink, gray
    }

    public struct Style: Equatable {
        public var symbol: String
        public var tint: Tint
    }

    /// Anahtar kelime → figür (ilk eşleşen kazanır; daha özel olanlar önce)
    static let keywordSymbols: [(keys: [String], symbol: String)] = [
        (["plank", "crunch", "sit_up", "situp", "dead_bug", "bird_dog", "hollow", "leg_raise", "ab_", "abs", "russian_twist", "core", "pallof", "side_bridge"], "figure.core.training"),
        (["stretch", "mobility", "cat_cow", "kedi", "yoga", "hip_opener", "foam"], "figure.flexibility"),
        (["treadmill", "walk", "incline_walk"], "figure.walk"),
        (["run", "sprint"], "figure.run"),
        (["bike", "cycle", "cycling"], "figure.indoor.cycle"),
        (["stair", "step_up", "stepper"], "figure.stair.stepper"),
        (["elliptical"], "figure.elliptical"),
        (["rowing_machine", "rower", "ergometer"], "figure.rower"),
        (["pull_up", "pullup", "chin_up", "chinup", "dip"], "figure.climbing"),
        (["squat", "lunge", "leg_press", "leg_extension", "leg_curl", "calf", "hip_thrust", "glute", "deadlift", "rdl", "romanian", "split", "hack", "abductor", "adductor", "step"], "figure.strengthtraining.functional"),
        (["curl", "tricep", "triceps", "pushdown", "skull", "kickback", "lateral_raise", "front_raise", "rear_delt", "shrug", "wrist"], "dumbbell.fill"),
        (["row", "pulldown", "pull_down", "face_pull", "pullover"], "figure.rower"),
        (["bench", "press", "fly", "flye", "push_up", "pushup", "chest", "pec"], "figure.strengthtraining.traditional"),
        (["swing", "clean", "snatch", "thruster", "burpee", "jump"], "figure.highintensity.intervaltraining"),
    ]

    public static func style(exerciseId: String, name: String = "", muscleGroup: String, equipment: String = "") -> Style {
        // Kelime başında eşleşme: "narrow" içindeki "row", "crunch" içindeki "run" eşleşmez
        let text = "_" + (exerciseId + "_" + name).lowercased()
            .replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: "-", with: "_") + "_"
        let tint = self.tint(muscleGroup: muscleGroup)
        for entry in keywordSymbols where entry.keys.contains(where: { text.contains("_" + $0) }) {
            return Style(symbol: entry.symbol, tint: tint)
        }
        return Style(symbol: fallbackSymbol(muscleGroup: muscleGroup, equipment: equipment), tint: tint)
    }

    static func fallbackSymbol(muscleGroup: String, equipment: String) -> String {
        switch muscleGroup.lowercased() {
        case "quadriceps", "hamstrings", "glutes", "calves", "legs", "adductors", "abductors":
            return "figure.strengthtraining.functional"
        case "core", "abs", "obliques", "lower_back":
            return "figure.core.training"
        case "biceps", "triceps", "forearms":
            return "dumbbell.fill"
        case "mobility", "flexibility":
            return "figure.flexibility"
        case "cardio", "full_body", "full body":
            return "figure.mixed.cardio"
        default:
            return equipment == "dumbbell" || equipment == "kettlebell" ? "dumbbell.fill" : "figure.strengthtraining.traditional"
        }
    }

    public static func tint(muscleGroup: String) -> Tint {
        switch muscleGroup.lowercased() {
        case "chest": return .red
        case "back", "lats", "traps", "lower_back": return .blue
        case "shoulders", "delts": return .orange
        case "biceps", "triceps", "forearms": return .purple
        case "quadriceps", "hamstrings", "glutes", "calves", "legs", "adductors", "abductors": return .green
        case "core", "abs", "obliques": return .yellow
        case "mobility", "flexibility": return .teal
        case "cardio", "full_body", "full body": return .pink
        default: return .indigo
        }
    }
}

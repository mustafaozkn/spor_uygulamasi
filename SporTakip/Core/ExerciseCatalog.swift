import Foundation

/// Uygulamaya gömülü hareket kütüphanesi. İnternet gerekmez.
/// Her hareketin İngilizce ve Türkçe adı ile salon argosundaki karşılıkları (aliases) tutulur;
/// arama iki dilde de çalışır ("göğüs dambıl", "lat çekiş", "barfiks", "pulldown" …).
/// `exerciseId` değerleri ChatGPT program JSON'undaki snake_case kimliklerle uyumludur.
public struct CatalogExercise: Identifiable, Equatable {
    public let id: String
    public let nameEN: String
    public let nameTR: String
    /// İngilizce ana kas grubu (ör. "Chest"); program JSON'u ile aynı biçim
    public let muscleGroup: String
    public let equipment: Equipment
    /// Hareket kalıbı: aynı kalıp = iyi alternatif (ör. horizontal_push)
    public let pattern: String
    public let secondaryMuscles: [String]
    public let aliases: [String]

    init(_ id: String, _ en: String, _ tr: String, _ muscle: String, _ eq: Equipment, _ pattern: String,
         _ secondary: String = "", _ aliases: String = "") {
        self.id = id
        nameEN = en
        nameTR = tr
        muscleGroup = muscle
        equipment = eq
        self.pattern = pattern
        secondaryMuscles = secondary.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        self.aliases = aliases.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// Aramada kullanılan normalize kelimeler (iki dil + kas + ekipman + kimlik).
    public var searchText: String {
        let parts: [String] = [nameEN, nameTR, id.replacingOccurrences(of: "_", with: " "), muscleGroup,
                               ExerciseCatalog.muscleTR(muscleGroup), equipment.rawValue, equipment.displayName,
                               ExerciseCatalog.equipmentAliases(equipment)] + aliases
        return ExerciseSearch.normalize(parts.joined(separator: " "))
    }
}

public enum ExerciseCatalog {
    public static func entry(_ id: String) -> CatalogExercise? { byId[id] }

    private static let byId: [String: CatalogExercise] = {
        var d: [String: CatalogExercise] = [:]
        for e in all where d[e.id] == nil { d[e.id] = e }
        return d
    }()

    private static let searchTexts: [String: String] = {
        var d: [String: String] = [:]
        for e in all { d[e.id] = e.searchText }
        return d
    }()

    static func cachedSearchText(_ e: CatalogExercise) -> String { searchTexts[e.id] ?? e.searchText }

    /// Kütüphanede ara; en iyi eşleşme önce. Boş sorgu → tümü (kas grubu, ad sırası).
    public static func search(_ query: String, limit: Int? = nil) -> [CatalogExercise] {
        let q = ExerciseSearch.tokens(query)
        let list: [CatalogExercise]
        if q.isEmpty {
            list = all.sorted { (a: CatalogExercise, b: CatalogExercise) -> Bool in
                a.muscleGroup != b.muscleGroup ? a.muscleGroup < b.muscleGroup : a.nameEN < b.nameEN
            }
        } else {
            let scored: [(CatalogExercise, Int)] = all.compactMap { e -> (CatalogExercise, Int)? in
                let s = ExerciseSearch.score(tokens: q, names: [e.nameEN, e.nameTR] + e.aliases,
                                             haystack: cachedSearchText(e))
                return s > 0 ? (e, s) : nil
            }
            let sorted = scored.sorted { (a: (CatalogExercise, Int), b: (CatalogExercise, Int)) -> Bool in
                a.1 != b.1 ? a.1 > b.1 : a.0.nameEN < b.0.nameEN
            }
            list = sorted.map { $0.0 }
        }
        if let limit { return Array(list.prefix(limit)) }
        return list
    }

    /// Bir hareketin yerine yapılabilecek hareketler: önce aynı hareket kalıbı, sonra aynı kas grubu.
    public static func similar(toId id: String, muscleGroup: String, limit: Int = 10) -> [CatalogExercise] {
        let me = entry(id)
        let muscle = (me?.muscleGroup ?? muscleGroup).lowercased()
        let pattern = me?.pattern ?? guessPattern(id: id)
        func rank(_ e: CatalogExercise) -> Int {
            var r = 0
            if let pattern, e.pattern == pattern { r += 10 }
            if e.muscleGroup.lowercased() == muscle { r += 5 }
            if let me, e.equipment != me.equipment { r += 1 }   // farklı ekipman = gerçek alternatif
            return r
        }
        var ranked: [(CatalogExercise, Int)] = []
        for e in all where e.id != id {
            let r = rank(e)
            if r >= 5 { ranked.append((e, r)) }
        }
        ranked.sort { (a: (CatalogExercise, Int), b: (CatalogExercise, Int)) -> Bool in
            a.1 != b.1 ? a.1 > b.1 : a.0.nameEN < b.0.nameEN
        }
        return ranked.prefix(limit).map { $0.0 }
    }

    /// Kütüphanede olmayan kimlikler için kalıbı kelimelerden tahmin eder.
    static func guessPattern(id: String) -> String? {
        let words = Set(id.split(separator: "_").map(String.init))
        var best: (String, Int)? = nil
        for e in all {
            let w = Set(e.id.split(separator: "_").map(String.init))
            let score = w.intersection(words).count * 2 - abs(w.count - words.count)
            if best == nil || score > best!.1 { best = (e.pattern, score) }
        }
        guard let best, best.1 >= 2 else { return nil }
        return best.0
    }

    public static func muscleTR(_ muscle: String) -> String {
        let m: [String: String] = [
            "chest": "Göğüs", "back": "Sırt", "lats": "Sırt kanat", "upper back": "Üst sırt", "lower back": "Bel",
            "shoulders": "Omuz", "rear delts": "Arka omuz", "quadriceps": "Ön bacak", "hamstrings": "Arka bacak",
            "glutes": "Kalça", "calves": "Baldır", "biceps": "Pazu ön kol", "triceps": "Arka kol",
            "forearms": "Ön kol bilek", "core": "Karın core", "abs": "Karın", "obliques": "Yan karın",
            "traps": "Trapez", "adductors": "İç bacak", "abductors": "Dış kalça", "full body": "Tüm vücut",
        ]
        return m[muscle.lowercased()] ?? muscle
    }

    static func equipmentAliases(_ e: Equipment) -> String {
        switch e {
        case .barbell: return "halter bar olimpik"
        case .dumbbell: return "dumbell dambil db"
        case .machine: return "makine makina aleti"
        case .cable: return "kablo makara cable"
        case .smithMachine: return "smith"
        case .kettlebell: return "kettlebell gulle"
        case .bodyweight: return "vucut agirligi kendi agirligi"
        case .band: return "lastik bant direnc"
        case .other: return ""
        }
    }

    // MARK: - Hareketler

    public static let all: [CatalogExercise] = chest + back + shoulders + legs + arms + core + other

    static let chest: [CatalogExercise] = [
        CatalogExercise("barbell_bench_press", "Barbell Bench Press", "Halterle Düz Bench Press", "Chest", .barbell, "horizontal_push", "Triceps, Front Delts", "bench|bench press|düz bench|göğüs press|yatay itiş"),
        CatalogExercise("dumbbell_bench_press", "Dumbbell Bench Press", "Dambılla Düz Bench Press", "Chest", .dumbbell, "horizontal_push", "Triceps, Front Delts", "dambıl bench|dumbbell press|db press|göğüs press"),
        CatalogExercise("machine_chest_press", "Machine Chest Press", "Göğüs Press Makinesi", "Chest", .machine, "horizontal_push", "Triceps, Front Delts", "chest press|göğüs itiş makinesi|oturarak göğüs press"),
        CatalogExercise("smith_machine_bench_press", "Smith Machine Bench Press", "Smith'te Bench Press", "Chest", .smithMachine, "horizontal_push", "Triceps", "smith bench"),
        CatalogExercise("barbell_incline_bench_press", "Incline Barbell Bench Press", "Halterle Eğik Bench Press", "Chest", .barbell, "incline_push", "Front Delts, Triceps", "incline bench|eğik bench|üst göğüs|incline press"),
        CatalogExercise("dumbbell_incline_press", "Incline Dumbbell Press", "Dambılla Eğik Press", "Chest", .dumbbell, "incline_push", "Front Delts, Triceps", "incline dumbbell|eğik dambıl press|üst göğüs"),
        CatalogExercise("machine_incline_chest_press", "Incline Machine Chest Press", "Eğik Göğüs Press Makinesi", "Chest", .machine, "incline_push", "Front Delts", "incline chest press|üst göğüs makinesi"),
        CatalogExercise("smith_machine_incline_press", "Smith Machine Incline Press", "Smith'te Eğik Press", "Chest", .smithMachine, "incline_push", "Front Delts", "smith incline"),
        CatalogExercise("barbell_decline_bench_press", "Decline Bench Press", "Halterle Ters Eğik Bench Press", "Chest", .barbell, "horizontal_push", "Triceps", "decline bench|alt göğüs"),
        CatalogExercise("dumbbell_decline_press", "Decline Dumbbell Press", "Dambılla Ters Eğik Press", "Chest", .dumbbell, "horizontal_push", "Triceps", "decline dambıl|alt göğüs"),
        CatalogExercise("dumbbell_fly", "Dumbbell Fly", "Dambıl Fly (Göğüs Açış)", "Chest", .dumbbell, "fly", "Front Delts", "fly|flye|göğüs açış|dambıl açış"),
        CatalogExercise("dumbbell_incline_fly", "Incline Dumbbell Fly", "Eğik Dambıl Fly", "Chest", .dumbbell, "fly", "Front Delts", "incline fly|eğik açış"),
        CatalogExercise("pec_deck", "Pec Deck Machine Fly", "Pec Deck (Kelebek Makinesi)", "Chest", .machine, "fly", "", "pec deck|kelebek|butterfly|machine fly|göğüs sıkıştırma"),
        CatalogExercise("cable_fly", "Cable Fly", "Kablo Fly", "Chest", .cable, "fly", "", "cable crossover|kablo çapraz|crossover|kablo göğüs açış"),
        CatalogExercise("cable_low_to_high_fly", "Low-to-High Cable Fly", "Alttan Üste Kablo Fly", "Chest", .cable, "fly", "Front Delts", "üst göğüs kablo|low to high"),
        CatalogExercise("push_up", "Push-Up", "Şınav", "Chest", .bodyweight, "horizontal_push", "Triceps, Core", "şınav|pushup|push up"),
        CatalogExercise("incline_push_up", "Incline Push-Up", "Eğik Şınav (Eller Yüksekte)", "Chest", .bodyweight, "horizontal_push", "Triceps", "kolay şınav|incline pushup"),
        CatalogExercise("chest_dip", "Chest Dip", "Göğüs Dips (Paralel Bar)", "Chest", .bodyweight, "dip", "Triceps", "dips|paralel|dip"),
        CatalogExercise("assisted_dip_machine", "Assisted Dip Machine", "Destekli Dips Makinesi", "Chest", .machine, "dip", "Triceps", "destekli dips|assisted dips"),
        CatalogExercise("dumbbell_pullover", "Dumbbell Pullover", "Dambıl Pullover", "Chest", .dumbbell, "pullover", "Lats", "pullover|pull over"),
    ]

    static let back: [CatalogExercise] = [
        CatalogExercise("lat_pulldown", "Lat Pulldown", "Lat Çekiş (Önden)", "Back", .cable, "vertical_pull", "Biceps, Rear Delts", "lat çekiş|lat pull|pulldown|sırt çekiş|kanat"),
        CatalogExercise("close_grip_lat_pulldown", "Close-Grip Lat Pulldown", "Dar Tutuş Lat Çekiş", "Back", .cable, "vertical_pull", "Biceps", "v bar pulldown|dar lat çekiş|üçgen tutamak"),
        CatalogExercise("machine_lat_pulldown", "Machine Lat Pulldown", "Makinede Lat Çekiş", "Back", .machine, "vertical_pull", "Biceps", "plate loaded pulldown|iso lateral pulldown"),
        CatalogExercise("single_arm_lat_pulldown", "Single-Arm Cable Pulldown", "Tek Kol Kablo Lat Çekiş", "Back", .cable, "vertical_pull", "Biceps", "tek kol pulldown"),
        CatalogExercise("pull_up", "Pull-Up", "Barfiks", "Back", .bodyweight, "vertical_pull", "Biceps", "barfiks|pullup|pull up|mekik değil barfiks"),
        CatalogExercise("chin_up", "Chin-Up", "Ters Tutuş Barfiks", "Back", .bodyweight, "vertical_pull", "Biceps", "chinup|chin up|ters barfiks"),
        CatalogExercise("assisted_pull_up_machine", "Assisted Pull-Up Machine", "Destekli Barfiks Makinesi", "Back", .machine, "vertical_pull", "Biceps", "destekli barfiks|assisted pullup|gravitron"),
        CatalogExercise("seated_cable_row", "Seated Cable Row", "Oturarak Kablo Kürek", "Back", .cable, "horizontal_pull", "Biceps, Rear Delts", "kürek|kablo kürek|cable row|oturarak çekiş|row"),
        CatalogExercise("machine_chest_supported_row", "Chest-Supported Machine Row", "Göğüs Destekli Kürek Makinesi", "Back", .machine, "horizontal_pull", "Biceps, Rear Delts", "machine row|kürek makinesi|seated row"),
        CatalogExercise("machine_row", "Machine Row", "Kürek Makinesi", "Back", .machine, "horizontal_pull", "Biceps", "row machine|iso lateral row|plate loaded row"),
        CatalogExercise("barbell_row", "Barbell Bent-Over Row", "Halterle Eğilerek Kürek", "Back", .barbell, "horizontal_pull", "Biceps, Lower Back", "bent over row|barbell row|eğilerek kürek|halter kürek"),
        CatalogExercise("dumbbell_one_arm_row", "One-Arm Dumbbell Row", "Tek Kol Dambıl Kürek", "Back", .dumbbell, "horizontal_pull", "Biceps, Rear Delts", "tek kol kürek|dambıl kürek|db row|one arm row"),
        CatalogExercise("dumbbell_chest_supported_row", "Chest-Supported Dumbbell Row", "Sehpa Destekli Dambıl Kürek", "Back", .dumbbell, "horizontal_pull", "Rear Delts", "incline row|seal row|sehpada kürek"),
        CatalogExercise("t_bar_row", "T-Bar Row", "T-Bar Kürek", "Back", .barbell, "horizontal_pull", "Biceps", "tbar|t bar"),
        CatalogExercise("cable_single_arm_row", "Single-Arm Cable Row", "Tek Kol Kablo Kürek", "Back", .cable, "horizontal_pull", "Biceps", "tek kol kablo kürek"),
        CatalogExercise("inverted_row", "Inverted Row", "Ters Kürek (Vücut Ağırlığı)", "Back", .bodyweight, "horizontal_pull", "Biceps", "australian pull up|ters kürek|trx row"),
        CatalogExercise("cable_straight_arm_pulldown", "Straight-Arm Cable Pulldown", "Düz Kol Kablo Çekiş", "Back", .cable, "pullover", "", "straight arm pulldown|düz kol pulldown|kablo pullover"),
        CatalogExercise("machine_pullover", "Machine Pullover", "Pullover Makinesi", "Back", .machine, "pullover", "", "pullover makinesi"),
        CatalogExercise("barbell_deadlift", "Barbell Deadlift", "Deadlift (Ölü Kaldırış)", "Back", .barbell, "hinge", "Glutes, Hamstrings, Lower Back", "deadlift|ölü kaldırış|conventional deadlift"),
        CatalogExercise("trap_bar_deadlift", "Trap Bar Deadlift", "Trap Bar Deadlift", "Quadriceps", .barbell, "hinge", "Glutes, Back", "hex bar|altıgen bar"),
        CatalogExercise("back_extension", "Back Extension (Hyperextension)", "Bel Ekstansiyonu (Hiperekstansiyon)", "Lower Back", .bodyweight, "back_extension", "Glutes, Hamstrings", "hyperextension|hiperekstansiyon|bel sehpası|45 derece"),
        CatalogExercise("machine_back_extension", "Machine Back Extension", "Bel Ekstansiyon Makinesi", "Lower Back", .machine, "back_extension", "Glutes", "bel makinesi"),
        CatalogExercise("barbell_shrug", "Barbell Shrug", "Halterle Shrug (Omuz Silkme)", "Traps", .barbell, "shrug", "", "shrug|omuz silkme|trapez"),
        CatalogExercise("dumbbell_shrug", "Dumbbell Shrug", "Dambılla Shrug", "Traps", .dumbbell, "shrug", "", "dambıl shrug|omuz silkme"),
        CatalogExercise("machine_shrug", "Machine Shrug", "Makinede Shrug", "Traps", .machine, "shrug", "", "shrug makinesi"),
    ]

    static let shoulders: [CatalogExercise] = [
        CatalogExercise("dumbbell_shoulder_press", "Dumbbell Shoulder Press", "Dambılla Omuz Press", "Shoulders", .dumbbell, "vertical_push", "Triceps", "omuz press|shoulder press|dambıl omuz|overhead press|ohp"),
        CatalogExercise("machine_shoulder_press", "Machine Shoulder Press", "Omuz Press Makinesi", "Shoulders", .machine, "vertical_push", "Triceps", "shoulder press makinesi|omuz makinesi"),
        CatalogExercise("barbell_overhead_press", "Barbell Overhead Press", "Halterle Ayakta Omuz Press", "Shoulders", .barbell, "vertical_push", "Triceps, Core", "military press|ohp|ayakta press|askeri press"),
        CatalogExercise("smith_machine_shoulder_press", "Smith Machine Shoulder Press", "Smith'te Omuz Press", "Shoulders", .smithMachine, "vertical_push", "Triceps", "smith omuz"),
        CatalogExercise("arnold_press", "Arnold Press", "Arnold Press", "Shoulders", .dumbbell, "vertical_push", "Triceps", "arnold"),
        CatalogExercise("landmine_press", "Landmine Press", "Landmine Press", "Shoulders", .barbell, "vertical_push", "Chest, Triceps", "landmine"),
        CatalogExercise("dumbbell_lateral_raise", "Dumbbell Lateral Raise", "Dambılla Yana Açış", "Shoulders", .dumbbell, "lateral_raise", "", "yana açış|lateral raise|yan omuz|side raise"),
        CatalogExercise("cable_lateral_raise", "Cable Lateral Raise", "Kabloda Yana Açış", "Shoulders", .cable, "lateral_raise", "", "kablo yana açış|cable lateral"),
        CatalogExercise("machine_lateral_raise", "Machine Lateral Raise", "Yana Açış Makinesi", "Shoulders", .machine, "lateral_raise", "", "yan omuz makinesi"),
        CatalogExercise("dumbbell_front_raise", "Dumbbell Front Raise", "Dambılla Öne Kaldırış", "Shoulders", .dumbbell, "front_raise", "", "front raise|öne açış|ön omuz"),
        CatalogExercise("cable_front_raise", "Cable Front Raise", "Kabloda Öne Kaldırış", "Shoulders", .cable, "front_raise", "", "kablo öne kaldırış"),
        CatalogExercise("plate_front_raise", "Plate Front Raise", "Plakayla Öne Kaldırış", "Shoulders", .other, "front_raise", "", "plaka kaldırış"),
        CatalogExercise("reverse_pec_deck", "Reverse Pec Deck", "Ters Kelebek (Arka Omuz)", "Rear Delts", .machine, "rear_delt", "Upper Back", "reverse fly makinesi|ters kelebek|arka omuz makinesi|rear delt"),
        CatalogExercise("dumbbell_rear_delt_fly", "Dumbbell Rear Delt Fly", "Dambılla Arka Omuz Açış", "Rear Delts", .dumbbell, "rear_delt", "Upper Back", "reverse fly|arka omuz|eğilerek açış|bent over raise"),
        CatalogExercise("cable_rear_delt_fly", "Cable Rear Delt Fly", "Kabloda Arka Omuz Açış", "Rear Delts", .cable, "rear_delt", "", "kablo arka omuz|cable reverse fly"),
        CatalogExercise("cable_face_pull", "Cable Face Pull", "Face Pull (Yüze Çekiş)", "Rear Delts", .cable, "rear_delt", "Traps, Upper Back", "face pull|yüze çekiş|halat çekiş"),
        CatalogExercise("band_pull_apart", "Band Pull-Apart", "Lastikle Açış", "Rear Delts", .band, "rear_delt", "Upper Back", "pull apart|lastik açış"),
        CatalogExercise("cable_upright_row", "Cable Upright Row", "Kabloda Dik Kürek", "Shoulders", .cable, "upright_row", "Traps", "upright row|dik kürek|çeneye çekiş"),
        CatalogExercise("dumbbell_upright_row", "Dumbbell Upright Row", "Dambılla Dik Kürek", "Shoulders", .dumbbell, "upright_row", "Traps", "dambıl dik kürek"),
        CatalogExercise("pike_push_up", "Pike Push-Up", "Pike Şınav", "Shoulders", .bodyweight, "vertical_push", "Triceps", "pike şınav|omuz şınavı"),
    ]

    static let legs: [CatalogExercise] = [
        CatalogExercise("barbell_back_squat", "Barbell Back Squat", "Halterle Squat (Arkadan)", "Quadriceps", .barbell, "squat", "Glutes, Adductors", "squat|çömelme|back squat|arka squat"),
        CatalogExercise("barbell_front_squat", "Barbell Front Squat", "Halterle Önden Squat", "Quadriceps", .barbell, "squat", "Glutes, Core", "front squat|önden squat"),
        CatalogExercise("smith_machine_squat", "Smith Machine Squat", "Smith'te Squat", "Quadriceps", .smithMachine, "squat", "Glutes", "smith squat"),
        CatalogExercise("hack_squat", "Hack Squat Machine", "Hack Squat Makinesi", "Quadriceps", .machine, "squat", "Glutes", "hack squat|hack"),
        CatalogExercise("pendulum_squat", "Pendulum Squat", "Pendulum Squat Makinesi", "Quadriceps", .machine, "squat", "Glutes", "pendulum"),
        CatalogExercise("belt_squat", "Belt Squat", "Kemerli Squat", "Quadriceps", .machine, "squat", "Glutes", "belt squat|kemer squat"),
        CatalogExercise("dumbbell_goblet_squat", "Dumbbell Goblet Squat", "Goblet Squat (Dambıl)", "Quadriceps", .dumbbell, "squat", "Glutes", "goblet|kadeh squat|dambıl squat"),
        CatalogExercise("kettlebell_goblet_squat", "Kettlebell Goblet Squat", "Goblet Squat (Kettlebell)", "Quadriceps", .kettlebell, "squat", "Glutes", "kettlebell squat"),
        CatalogExercise("bodyweight_squat", "Bodyweight Squat", "Vücut Ağırlığıyla Squat", "Quadriceps", .bodyweight, "squat", "Glutes", "air squat|ağırlıksız squat|çömelme"),
        CatalogExercise("leg_press", "Leg Press", "Leg Press (Bacak Pres)", "Quadriceps", .machine, "squat", "Glutes", "bacak pres|leg pres|45 derece pres|ayak pres"),
        CatalogExercise("horizontal_leg_press", "Seated Leg Press", "Oturarak Bacak Pres Makinesi", "Quadriceps", .machine, "squat", "Glutes", "oturarak leg press|yatay leg press"),
        CatalogExercise("leg_extension", "Leg Extension", "Leg Extension (Ön Bacak Açma)", "Quadriceps", .machine, "knee_extension", "", "bacak açma|ön bacak makinesi|quadriceps makinesi|leg ext"),
        CatalogExercise("dumbbell_bulgarian_split_squat", "Bulgarian Split Squat", "Bulgar Squat (Dambıl)", "Quadriceps", .dumbbell, "lunge", "Glutes", "bulgarian|bulgar|split squat|tek bacak squat"),
        CatalogExercise("dumbbell_walking_lunge", "Dumbbell Walking Lunge", "Dambılla Yürüyerek Lunge", "Quadriceps", .dumbbell, "lunge", "Glutes", "lunge|hamle|yürüyerek hamle|walking lunge"),
        CatalogExercise("dumbbell_reverse_lunge", "Dumbbell Reverse Lunge", "Dambılla Geri Lunge", "Quadriceps", .dumbbell, "lunge", "Glutes", "geri hamle|reverse lunge"),
        CatalogExercise("barbell_lunge", "Barbell Lunge", "Halterle Lunge", "Quadriceps", .barbell, "lunge", "Glutes", "halter hamle"),
        CatalogExercise("smith_machine_split_squat", "Smith Machine Split Squat", "Smith'te Split Squat", "Quadriceps", .smithMachine, "lunge", "Glutes", "smith lunge"),
        CatalogExercise("dumbbell_step_up", "Dumbbell Step-Up", "Dambılla Basamak Çıkma", "Quadriceps", .dumbbell, "lunge", "Glutes", "step up|basamak|kutuya çıkma"),
        CatalogExercise("barbell_romanian_deadlift", "Barbell Romanian Deadlift", "Halterle Romanian Deadlift", "Hamstrings", .barbell, "hinge", "Glutes, Lower Back", "rdl|romanian|rumen deadlift|düz bacak deadlift"),
        CatalogExercise("dumbbell_romanian_deadlift", "Dumbbell Romanian Deadlift", "Dambılla Romanian Deadlift", "Hamstrings", .dumbbell, "hinge", "Glutes, Lower Back", "dambıl rdl|db rdl|rumen deadlift"),
        CatalogExercise("stiff_leg_deadlift", "Stiff-Leg Deadlift", "Düz Bacak Deadlift", "Hamstrings", .barbell, "hinge", "Glutes, Lower Back", "stiff leg|sldl"),
        CatalogExercise("single_leg_romanian_deadlift", "Single-Leg Romanian Deadlift", "Tek Bacak Romanian Deadlift", "Hamstrings", .dumbbell, "hinge", "Glutes", "tek bacak rdl"),
        CatalogExercise("good_morning", "Good Morning", "Good Morning", "Hamstrings", .barbell, "hinge", "Lower Back", "günaydın"),
        CatalogExercise("cable_pull_through", "Cable Pull-Through", "Kablo Pull-Through", "Glutes", .cable, "hinge", "Hamstrings", "pull through"),
        CatalogExercise("kettlebell_swing", "Kettlebell Swing", "Kettlebell Swing", "Glutes", .kettlebell, "hinge", "Hamstrings, Core", "swing|salınım"),
        CatalogExercise("lying_leg_curl", "Lying Leg Curl", "Yüzüstü Leg Curl (Arka Bacak)", "Hamstrings", .machine, "knee_flexion", "Calves", "leg curl|arka bacak makinesi|yatarak leg curl|hamstring curl"),
        CatalogExercise("seated_leg_curl", "Seated Leg Curl", "Oturarak Leg Curl", "Hamstrings", .machine, "knee_flexion", "", "oturarak arka bacak|seated curl|leg curl"),
        CatalogExercise("standing_leg_curl", "Standing Single-Leg Curl", "Ayakta Tek Bacak Leg Curl", "Hamstrings", .machine, "knee_flexion", "", "ayakta leg curl"),
        CatalogExercise("nordic_curl", "Nordic Hamstring Curl", "Nordic Curl", "Hamstrings", .bodyweight, "knee_flexion", "", "nordic|nordik"),
        CatalogExercise("barbell_hip_thrust", "Barbell Hip Thrust", "Halterle Hip Thrust (Kalça İtiş)", "Glutes", .barbell, "hip_thrust", "Hamstrings", "hip thrust|kalça itiş|kalça köprüsü"),
        CatalogExercise("machine_hip_thrust", "Machine Hip Thrust", "Hip Thrust Makinesi", "Glutes", .machine, "hip_thrust", "Hamstrings", "hip thrust makinesi|kalça itiş makinesi"),
        CatalogExercise("smith_machine_hip_thrust", "Smith Machine Hip Thrust", "Smith'te Hip Thrust", "Glutes", .smithMachine, "hip_thrust", "Hamstrings", "smith hip thrust"),
        CatalogExercise("glute_bridge", "Glute Bridge", "Kalça Köprüsü", "Glutes", .bodyweight, "hip_thrust", "Hamstrings", "köprü|bridge|glute bridge"),
        CatalogExercise("cable_glute_kickback", "Cable Glute Kickback", "Kabloda Kalça Geri Tekme", "Glutes", .cable, "hip_extension", "", "kickback|geri tekme|kalça tekme"),
        CatalogExercise("machine_glute_kickback", "Machine Glute Kickback", "Kalça Geri Tekme Makinesi", "Glutes", .machine, "hip_extension", "", "glute machine|kalça makinesi"),
        CatalogExercise("hip_abduction_machine", "Hip Abduction Machine", "Dış Bacak (Abductor) Makinesi", "Abductors", .machine, "abduction", "Glutes", "abductor|dış bacak|bacak açma makinesi|abduction"),
        CatalogExercise("cable_hip_abduction", "Cable Hip Abduction", "Kabloda Yana Bacak Açış", "Abductors", .cable, "abduction", "Glutes", "kablo abduction"),
        CatalogExercise("hip_adduction_machine", "Hip Adduction Machine", "İç Bacak (Adductor) Makinesi", "Adductors", .machine, "adduction", "", "adductor|iç bacak|bacak kapama makinesi|adduction"),
        CatalogExercise("standing_calf_raise", "Standing Calf Raise Machine", "Ayakta Baldır Makinesi", "Calves", .machine, "calf", "", "baldır|calf raise|parmak ucu|kalf"),
        CatalogExercise("seated_calf_raise", "Seated Calf Raise", "Oturarak Baldır Makinesi", "Calves", .machine, "calf", "", "oturarak baldır|seated calf"),
        CatalogExercise("leg_press_calf_raise", "Leg Press Calf Raise", "Leg Press'te Baldır", "Calves", .machine, "calf", "", "leg presste baldır"),
        CatalogExercise("smith_machine_calf_raise", "Smith Machine Calf Raise", "Smith'te Baldır", "Calves", .smithMachine, "calf", "", "smith baldır"),
        CatalogExercise("dumbbell_calf_raise", "Dumbbell Calf Raise", "Dambılla Baldır", "Calves", .dumbbell, "calf", "", "tek bacak baldır|dambıl baldır"),
    ]

    static let arms: [CatalogExercise] = [
        CatalogExercise("dumbbell_biceps_curl", "Dumbbell Biceps Curl", "Dambılla Biceps Curl", "Biceps", .dumbbell, "biceps_curl", "Forearms", "biceps|pazu|curl|dambıl curl|ön kol curl"),
        CatalogExercise("barbell_curl", "Barbell Curl", "Halterle Biceps Curl", "Biceps", .barbell, "biceps_curl", "Forearms", "barbell curl|halter curl|pazu"),
        CatalogExercise("ez_bar_curl", "EZ-Bar Curl", "EZ Bar Curl", "Biceps", .barbell, "biceps_curl", "Forearms", "ez bar|zigzag bar|kırık bar"),
        CatalogExercise("cable_biceps_curl", "Cable Biceps Curl", "Kabloda Biceps Curl", "Biceps", .cable, "biceps_curl", "", "kablo curl|cable curl"),
        CatalogExercise("machine_biceps_curl", "Machine Biceps Curl", "Biceps Makinesi", "Biceps", .machine, "biceps_curl", "", "biceps makinesi|curl makinesi"),
        CatalogExercise("preacher_curl", "Preacher Curl", "Scott Curl (Preacher)", "Biceps", .barbell, "biceps_curl", "", "scott|preacher|larry scott"),
        CatalogExercise("dumbbell_preacher_curl", "Dumbbell Preacher Curl", "Dambılla Scott Curl", "Biceps", .dumbbell, "biceps_curl", "", "dambıl scott"),
        CatalogExercise("dumbbell_incline_curl", "Incline Dumbbell Curl", "Eğik Sehpada Dambıl Curl", "Biceps", .dumbbell, "biceps_curl", "", "incline curl|eğik curl"),
        CatalogExercise("concentration_curl", "Concentration Curl", "Konsantrasyon Curl", "Biceps", .dumbbell, "biceps_curl", "", "konsantrasyon"),
        CatalogExercise("bayesian_cable_curl", "Bayesian Cable Curl", "Bayesian Kablo Curl", "Biceps", .cable, "biceps_curl", "", "bayesian|arkadan kablo curl"),
        CatalogExercise("dumbbell_hammer_curl", "Dumbbell Hammer Curl", "Çekiç Curl (Hammer)", "Biceps", .dumbbell, "hammer_curl", "Forearms", "hammer|çekiç|hammer curl"),
        CatalogExercise("cable_rope_hammer_curl", "Cable Rope Hammer Curl", "Halatla Hammer Curl", "Biceps", .cable, "hammer_curl", "Forearms", "halat hammer|rope curl"),
        CatalogExercise("triceps_pushdown", "Cable Triceps Pushdown", "Kabloda Triceps Pushdown", "Triceps", .cable, "triceps_pushdown", "", "pushdown|triceps|arka kol|kablo itiş|pressdown"),
        CatalogExercise("rope_triceps_pushdown", "Rope Triceps Pushdown", "Halatla Triceps Pushdown", "Triceps", .cable, "triceps_pushdown", "", "halat pushdown|rope pushdown|arka kol halat"),
        CatalogExercise("cable_overhead_triceps_extension", "Overhead Cable Triceps Extension", "Kabloda Baş Üstü Triceps Uzatma", "Triceps", .cable, "triceps_overhead", "", "overhead extension|baş üstü triceps|kablo arkadan uzatma"),
        CatalogExercise("dumbbell_overhead_triceps_extension", "Dumbbell Overhead Triceps Extension", "Dambılla Baş Üstü Triceps", "Triceps", .dumbbell, "triceps_overhead", "", "french press|fransız press|dambıl baş üstü"),
        CatalogExercise("ez_bar_skull_crusher", "EZ-Bar Skull Crusher", "EZ Bar Skull Crusher (Alın Kırıcı)", "Triceps", .barbell, "triceps_overhead", "", "skull crusher|alın kırıcı|lying triceps extension"),
        CatalogExercise("dumbbell_skull_crusher", "Dumbbell Skull Crusher", "Dambılla Skull Crusher", "Triceps", .dumbbell, "triceps_overhead", "", "yatarak dambıl triceps"),
        CatalogExercise("machine_triceps_extension", "Machine Triceps Extension", "Triceps Makinesi", "Triceps", .machine, "triceps_pushdown", "", "triceps makinesi|arka kol makinesi"),
        CatalogExercise("triceps_dip", "Triceps Dip", "Triceps Dips", "Triceps", .bodyweight, "dip", "Chest", "dips|arka kol dips"),
        CatalogExercise("bench_dip", "Bench Dip", "Sehpada Dips", "Triceps", .bodyweight, "dip", "", "sehpa dips|bench dips"),
        CatalogExercise("close_grip_bench_press", "Close-Grip Bench Press", "Dar Tutuş Bench Press", "Triceps", .barbell, "horizontal_push", "Chest", "dar bench|close grip"),
        CatalogExercise("dumbbell_triceps_kickback", "Dumbbell Triceps Kickback", "Dambılla Triceps Kickback", "Triceps", .dumbbell, "triceps_pushdown", "", "kickback|geri itiş"),
        CatalogExercise("diamond_push_up", "Diamond Push-Up", "Elmas Şınav", "Triceps", .bodyweight, "horizontal_push", "Chest", "dar şınav|elmas şınav"),
        CatalogExercise("dumbbell_wrist_curl", "Dumbbell Wrist Curl", "Dambılla Bilek Curl", "Forearms", .dumbbell, "wrist", "", "bilek|wrist curl|ön kol"),
        CatalogExercise("reverse_curl", "Reverse Barbell Curl", "Ters Tutuş Curl", "Forearms", .barbell, "wrist", "Biceps", "ters curl|reverse curl"),
        CatalogExercise("farmers_walk", "Farmer's Walk", "Çiftçi Yürüyüşü", "Forearms", .dumbbell, "carry", "Traps, Core", "farmer|çiftçi yürüyüşü|taşıma|carry"),
        CatalogExercise("dead_hang", "Dead Hang", "Barda Asılı Durma", "Forearms", .bodyweight, "carry", "Lats", "asılma|barda asılı|hang"),
    ]

    static let core: [CatalogExercise] = [
        CatalogExercise("plank", "Plank", "Plank", "Core", .bodyweight, "anti_extension", "Shoulders", "plank|köprü duruşu"),
        CatalogExercise("side_plank", "Side Plank", "Yan Plank", "Obliques", .bodyweight, "anti_lateral", "Core", "yan plank"),
        CatalogExercise("crunch", "Crunch", "Mekik (Crunch)", "Abs", .bodyweight, "core_flexion", "", "mekik|crunch|karın"),
        CatalogExercise("cable_crunch", "Cable Crunch", "Kabloda Mekik", "Abs", .cable, "core_flexion", "", "kablo mekik|diz çökerek kablo karın"),
        CatalogExercise("machine_crunch", "Machine Crunch", "Karın Makinesi", "Abs", .machine, "core_flexion", "", "karın makinesi|ab machine"),
        CatalogExercise("decline_sit_up", "Decline Sit-Up", "Eğik Sehpada Mekik", "Abs", .bodyweight, "core_flexion", "", "sit up|mekik sehpası"),
        CatalogExercise("hanging_leg_raise", "Hanging Leg Raise", "Asılı Bacak Kaldırma", "Abs", .bodyweight, "leg_raise", "Core", "asılı bacak|leg raise|barda bacak kaldırma"),
        CatalogExercise("hanging_knee_raise", "Hanging Knee Raise", "Asılı Diz Çekme", "Abs", .bodyweight, "leg_raise", "", "diz çekme|knee raise"),
        CatalogExercise("captains_chair_knee_raise", "Captain's Chair Knee Raise", "Paralelde Diz Çekme", "Abs", .bodyweight, "leg_raise", "", "captain chair|roman chair"),
        CatalogExercise("lying_leg_raise", "Lying Leg Raise", "Yatarak Bacak Kaldırma", "Abs", .bodyweight, "leg_raise", "", "yerde bacak kaldırma|alt karın"),
        CatalogExercise("ab_wheel_rollout", "Ab Wheel Rollout", "Karın Tekerleği", "Core", .other, "anti_extension", "Lats", "ab wheel|tekerlek|rollout"),
        CatalogExercise("dead_bug", "Dead Bug", "Dead Bug (Ölü Böcek)", "Core", .bodyweight, "anti_extension", "", "ölü böcek|deadbug"),
        CatalogExercise("bird_dog", "Bird Dog", "Bird Dog (Kuş Köpek)", "Core", .bodyweight, "anti_extension", "Lower Back", "kuş köpek|birddog"),
        CatalogExercise("cable_pallof_press", "Pallof Press", "Pallof Press", "Core", .cable, "anti_rotation", "Obliques", "pallof|anti rotasyon"),
        CatalogExercise("cable_woodchop", "Cable Woodchop", "Kabloda Odun Kesme", "Obliques", .cable, "rotation", "Core", "woodchop|odun kesme|rotasyon"),
        CatalogExercise("russian_twist", "Russian Twist", "Rus Dönüşü", "Obliques", .bodyweight, "rotation", "", "russian twist|rus twist|yan karın"),
        CatalogExercise("mountain_climber", "Mountain Climber", "Dağ Tırmanışı", "Core", .bodyweight, "anti_extension", "Shoulders", "mountain climber|dağcı"),
        CatalogExercise("bicycle_crunch", "Bicycle Crunch", "Bisiklet Mekik", "Obliques", .bodyweight, "rotation", "Abs", "bisiklet mekik|bicycle"),
        CatalogExercise("hollow_hold", "Hollow Body Hold", "Hollow Duruş", "Core", .bodyweight, "anti_extension", "", "hollow|kayık"),
        CatalogExercise("suitcase_carry", "Suitcase Carry", "Tek Taraflı Taşıma", "Obliques", .dumbbell, "carry", "Forearms", "bavul taşıma|tek el taşıma"),
    ]

    static let other: [CatalogExercise] = [
        CatalogExercise("burpee", "Burpee", "Burpee", "Full Body", .bodyweight, "conditioning", "", "burpi"),
        CatalogExercise("jumping_jack", "Jumping Jack", "Jumping Jack (Zıplayarak Açılma)", "Full Body", .bodyweight, "conditioning", "", "zıplama|jumping jacks"),
        CatalogExercise("box_jump", "Box Jump", "Kutuya Sıçrama", "Quadriceps", .bodyweight, "conditioning", "Glutes, Calves", "box jump|sıçrama|pliometrik"),
        CatalogExercise("battle_rope", "Battle Rope", "Savaş Halatı", "Full Body", .other, "conditioning", "Shoulders", "battle rope|halat sallama"),
        CatalogExercise("sled_push", "Sled Push", "Kızak İtme", "Quadriceps", .other, "conditioning", "Glutes", "kızak|sled|prowler"),
        CatalogExercise("rowing_machine", "Rowing Machine", "Kürek Ergometresi", "Full Body", .machine, "conditioning", "Back", "rower|kürek makinesi kardiyo|ergometre|concept2"),
        CatalogExercise("kettlebell_clean_and_press", "Kettlebell Clean and Press", "Kettlebell Clean & Press", "Full Body", .kettlebell, "conditioning", "Shoulders", "clean and press"),
        CatalogExercise("dumbbell_thruster", "Dumbbell Thruster", "Dambıl Thruster", "Full Body", .dumbbell, "conditioning", "Shoulders, Quadriceps", "thruster|squat press"),
    ]
}

/// Türkçe/İngilizce hareket araması: büyük-küçük harf ve Türkçe karakter duyarsız,
/// kelime sırası önemsiz, kelime başları yeterli ("lat çek" → "Lat Çekiş").
public enum ExerciseSearch {
    public static func normalize(_ s: String) -> String {
        let map: [Character: Character] = ["ç": "c", "ğ": "g", "ı": "i", "ö": "o", "ş": "s", "ü": "u",
                                           "â": "a", "î": "i", "û": "u", "é": "e"]
        var out = ""
        for ch in s.replacingOccurrences(of: "İ", with: "i").replacingOccurrences(of: "I", with: "ı").lowercased() {
            let c = map[ch] ?? ch
            if c.isLetter || c.isNumber { out.append(c) } else { out.append(" ") }
        }
        return out.split(separator: " ").joined(separator: " ")
    }

    public static func tokens(_ query: String) -> [String] {
        normalize(query).split(separator: " ").map(String.init)
    }

    /// 0 = eşleşmedi. Her sorgu kelimesi bir kelimenin başında (ya da birleşik kelimenin içinde) geçmeli.
    public static func score(tokens: [String], names: [String], haystack: String) -> Int {
        guard !tokens.isEmpty else { return 1 }
        let words = haystack.split(separator: " ")
        let joined = haystack.replacingOccurrences(of: " ", with: "")
        var total = 0
        for t in tokens {
            if words.contains(where: { $0 == t }) { total += 3 }
            else if words.contains(where: { $0.hasPrefix(t) }) { total += 2 }
            else if t.count >= 3 && joined.contains(t) { total += 1 }
            else { return 0 }
        }
        let q = tokens.joined(separator: " ")
        let normNames = names.map(normalize)
        if normNames.contains(q) { total += 20 }
        else if normNames.contains(where: { $0.hasPrefix(q) }) { total += 10 }
        else if normNames.contains(where: { $0.contains(q) }) { total += 5 }
        return total
    }

    /// Kullanıcının kendi hareketi için: adı + kimliği + (kütüphanede varsa) Türkçe adı ve eşanlamlıları.
    public static func matches(query: String, name: String, exerciseId: String, muscleGroup: String = "") -> Int {
        let t = tokens(query)
        guard !t.isEmpty else { return 1 }
        var names = [name]
        var hay = [name, exerciseId.replacingOccurrences(of: "_", with: " "), muscleGroup,
                   ExerciseCatalog.muscleTR(muscleGroup)]
        if let e = ExerciseCatalog.entry(exerciseId) {
            names += [e.nameTR] + e.aliases
            hay.append(ExerciseCatalog.cachedSearchText(e))
        }
        return score(tokens: t, names: names, haystack: normalize(hay.joined(separator: " ")))
    }
}

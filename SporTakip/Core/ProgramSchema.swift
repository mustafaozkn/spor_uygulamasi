import Foundation

// MARK: - Doğrulanmış program taslağı (veritabanından bağımsız)

/// JSON'dan okunup doğrulanmış program. Veritabanına yazılmadan önce ön izleme
/// için kullanılır. SwiftData'ya hiçbir bağımlılığı yoktur.
public struct ProgramDraft: Equatable {
    public var schemaVersion: String
    public var programId: String
    public var programVersion: Int
    public var name: String
    public var description: String
    public var daysPerWeekMin: Int?
    public var daysPerWeekMax: Int?
    public var rotation: String
    public var weightUnit: String
    public var workouts: [DraftWorkout]
    /// Programda geçen (ana hareket + alternatif + kütüphane) tüm hareketler.
    public var exerciseDefinitions: [DraftExerciseDefinition]
    /// "gym" (ana program, rotasyonlu) veya "home" (ev rutini, rotasyonu etkilemez). Şema 1.1.
    public var category: String = ProgramCategory.gym.rawValue
    /// Ev rutinleri için tür: core, stretching, mobility ... Şema 1.1.
    public var routineType: String = ""

    public var totalExerciseCount: Int { workouts.reduce(0) { $0 + $1.exercises.count } }
}

public struct DraftWorkout: Equatable, Identifiable {
    public var id: String
    public var name: String
    public var notes: String
    public var exercises: [DraftExercise]
}

public struct DraftExercise: Equatable, Identifiable {
    /// Programdaki hareket kaydının kimliği (exercise_id'den ayrıdır).
    public var entryId: String
    /// Kalıcı hareket kimliği.
    public var exerciseId: String
    public var name: String
    public var sets: Int
    public var warmupSets: Int
    public var repsMin: Int
    public var repsMax: Int
    public var restSeconds: Int
    public var targetRIR: Double?
    public var muscleGroup: String
    public var secondaryMuscles: [String]
    public var equipment: Equipment
    public var alternatives: [String]
    public var notes: String
    // Şema 1.1 alanları (1.0 dosyalarında varsayılanlar kullanılır)
    public var tracking: TrackingType = .reps
    /// Taraf bazlı (sol/sağ ayrı) takip
    public var perSide: Bool = false
    public var durationMin: Int? = nil
    public var durationMax: Int? = nil
    /// Hedef/başlangıç ağırlığı, kg
    public var targetWeight: Double? = nil

    public var id: String { entryId }

    public var repsText: String { repsMin == repsMax ? "\(repsMin)" : "\(repsMin)-\(repsMax)" }

    /// "3 × 8-12" veya "3 × 30-45 sn" (+ "her taraf")
    public var targetText: String {
        let core: String
        if tracking == .time {
            core = "\(sets) × \(ProgramSchema.durationText(min: durationMin, max: durationMax))"
        } else {
            core = "\(sets) × \(repsText)"
        }
        return perSide ? core + " (her taraf)" : core
    }
}

public enum ProgramCategory: String, CaseIterable, Codable, Identifiable {
    /// Spor salonu programı: sıralı rotasyon, aktif program
    case gym
    /// Ev rutini: core, esneme, hareketlilik. Ana rotasyonu etkilemez.
    case home

    public var id: String { rawValue }
    public var title: String { self == .gym ? "Spor salonu" : "Ev rutini" }

    public static func parse(_ raw: String?) -> ProgramCategory? {
        guard let r = raw?.trimmingCharacters(in: .whitespaces).lowercased(), !r.isEmpty else { return nil }
        switch r {
        case "gym", "main", "salon": return .gym
        case "home", "ev", "routine": return .home
        default: return nil
        }
    }
}

public enum RoutineType: String, CaseIterable, Identifiable {
    case core, stretching, mobility, other
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .core: return "Core"
        case .stretching: return "Esneme"
        case .mobility: return "Hareketlilik"
        case .other: return "Diğer"
        }
    }
    public static func parse(_ raw: String) -> RoutineType { RoutineType(rawValue: raw.lowercased()) ?? (raw.isEmpty ? .other : .other) }
}

public struct DraftExerciseDefinition: Equatable, Identifiable {
    public var exerciseId: String
    public var name: String
    public var muscleGroup: String
    public var secondaryMuscles: [String]
    public var equipment: Equipment
    /// Ekipman JSON'da açıkça verildi mi (yoksa id'den tahmin edildi)?
    public var equipmentExplicit: Bool
    /// İsim JSON'da açıkça verildi mi (alternatiflerde id'den üretilebilir)?
    public var nameExplicit: Bool

    public var id: String { exerciseId }
}

// MARK: - Doğrulama sonucu

public struct ValidationIssue: Equatable, Identifiable, CustomStringConvertible {
    public enum Severity: String { case error, warning }
    public var severity: Severity
    /// JSON içindeki konum, ör. `workouts[0].exercises[2].reps_max`
    public var path: String
    public var message: String

    public var id: String { "\(severity.rawValue)|\(path)|\(message)" }
    public var description: String { path.isEmpty ? message : "\(path): \(message)" }
}

public struct ValidationResult {
    public var draft: ProgramDraft?
    public var errors: [ValidationIssue]
    public var warnings: [ValidationIssue]
    public var isValid: Bool { draft != nil && errors.isEmpty }
}

// MARK: - Doğrulayıcı

public enum ProgramSchema {
    public static let currentVersion = "1.1"
    /// Uyarı vermeden okunan sürümler
    public static let knownVersions: Set<String> = ["1.0", "1.1"]

    public static func durationText(min: Int?, max: Int?) -> String {
        switch (min, max) {
        case let (a?, b?) where a != b: return "\(a)-\(b) sn"
        case let (a?, _): return "\(a) sn"
        case let (nil, b?): return "\(b) sn"
        default: return "süre"
        }
    }
    public static let supportedMajor = 1

    static let idPattern = try! NSRegularExpression(pattern: "^[a-z0-9][a-z0-9_\\-\\.]{0,63}$")

    static let knownTopLevelKeys: Set<String> = [
        "schema_version", "program_id", "program_version", "name", "description",
        "days_per_week", "rotation", "weight_unit", "workouts", "exercise_library",
        "notes", "author", "created_at", "goal", "change_log", "changelog", "category", "routine_type",
    ]
    static let knownWorkoutKeys: Set<String> = ["id", "name", "notes", "exercises", "estimated_minutes"]
    static let knownExerciseKeys: Set<String> = [
        "exercise_id", "entry_id", "name", "sets", "warmup_sets", "reps", "reps_min", "reps_max",
        "rest_seconds", "target_rir", "muscle_group", "secondary_muscles", "equipment",
        "alternatives", "notes", "tempo", "superset",
        "tracking", "per_side", "duration_seconds", "duration_seconds_min", "duration_seconds_max", "target_weight",
    ]

    public static func isValidId(_ s: String) -> Bool {
        idPattern.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    /// ChatGPT çıktısı bazen ```json ... ``` blokları veya baştaki/sondaki açıklamalar
    /// içerebilir. İlk `{` ile son `}` arasını alarak temizler.
    public static func extractJSONText(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "\u{FEFF}", with: "")
        // Akıllı tırnakları düzelt (Notlar uygulamasından kopyalamada olabiliyor)
        text = text.replacingOccurrences(of: "\u{201C}", with: "\"")
            .replacingOccurrences(of: "\u{201D}", with: "\"")
        if let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first < last {
            return String(text[first...last])
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func validate(text: String) -> ValidationResult {
        let cleaned = extractJSONText(text)
        guard !cleaned.isEmpty else {
            return ValidationResult(draft: nil, errors: [.init(severity: .error, path: "", message: "JSON metni boş.")], warnings: [])
        }
        guard let data = cleaned.data(using: .utf8) else {
            return ValidationResult(draft: nil, errors: [.init(severity: .error, path: "", message: "Metin UTF-8 olarak okunamadı.")], warnings: [])
        }
        return validate(data: data)
    }

    public static func validate(data: Data) -> ValidationResult {
        let root: Any
        do {
            root = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            let ns = error as NSError
            var detail = ""
            if let d = ns.userInfo["NSDebugDescription"] as? String { detail = " (\(d))" }
            return ValidationResult(draft: nil, errors: [.init(severity: .error, path: "", message: "Geçerli bir JSON değil\(detail). Virgül, tırnak ve parantezleri kontrol edin.")], warnings: [])
        }
        guard let obj = root as? [String: Any] else {
            return ValidationResult(draft: nil, errors: [.init(severity: .error, path: "", message: "En üst seviye bir JSON nesnesi ({ ... }) olmalı.")], warnings: [])
        }
        var v = Validator()
        let draft = v.program(obj)
        return ValidationResult(draft: v.errors.isEmpty ? draft : nil, errors: v.errors, warnings: v.warnings)
    }
}

/// Alan alan doğrulama yapan yardımcı. Bütün hataları toplar (ilk hatada durmaz).
struct Validator {
    var errors: [ValidationIssue] = []
    var warnings: [ValidationIssue] = []
    /// alternatives içinde obje biçiminde ({exercise_id, name, ...}) verilen tanımlar
    var inlineAlternativeDefinitions: [(DraftExerciseDefinition, String)] = []
    /// JSON'daki ağırlıkların birimi (target_weight kg'a çevrilir)
    var unit: WeightUnit = .kg

    mutating func error(_ path: String, _ msg: String) { errors.append(.init(severity: .error, path: path, message: msg)) }
    mutating func warn(_ path: String, _ msg: String) { warnings.append(.init(severity: .warning, path: path, message: msg)) }

    // MARK: Tip yardımcıları

    /// JSONSerialization true/false değerlerini NSNumber olarak döndürür; `is Bool`
    /// 0 ve 1 sayıları için de true verdiğinden objCType ile ayırt edilir.
    func isJSONBool(_ v: Any) -> Bool {
        guard let n = v as? NSNumber else { return v is Bool }
        return String(cString: n.objCType) == "c"
    }

    mutating func string(_ obj: [String: Any], _ key: String, path: String, required: Bool) -> String? {
        guard let raw = obj[key], !(raw is NSNull) else {
            if required { error(join(path, key), "Zorunlu alan eksik.") }
            return nil
        }
        if let s = raw as? String {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty && required { error(join(path, key), "Boş olamaz.") ; return nil }
            return t
        }
        if let n = raw as? NSNumber, !isJSONBool(raw) {
            // "id": 1 gibi sayısal değerleri metne çevirerek kabul et
            warn(join(path, key), "Metin bekleniyordu, sayı metne çevrildi.")
            return n.stringValue
        }
        error(join(path, key), "Metin (string) olmalı.")
        return nil
    }

    mutating func int(_ obj: [String: Any], _ key: String, path: String, required: Bool, min: Int, max: Int) -> Int? {
        guard let raw = obj[key], !(raw is NSNull) else {
            if required { error(join(path, key), "Zorunlu alan eksik.") }
            return nil
        }
        var value: Int?
        if isJSONBool(raw) {
            value = nil
        } else if let n = raw as? NSNumber {
            let d = n.doubleValue
            if d.rounded() == d { value = Int(d) } else {
                error(join(path, key), "Tam sayı olmalı (bulunan: \(n)).")
                return nil
            }
        } else if let s = raw as? String, let i = Int(s.trimmingCharacters(in: .whitespaces)) {
            warn(join(path, key), "Sayı metin olarak yazılmış (\"\(s)\"), sayıya çevrildi.")
            value = i
        }
        guard let v = value else {
            error(join(path, key), "Tam sayı olmalı.")
            return nil
        }
        if v < min || v > max {
            error(join(path, key), "\(min) ile \(max) arasında olmalı (bulunan: \(v)).")
            return nil
        }
        return v
    }

    mutating func double(_ obj: [String: Any], _ key: String, path: String, min: Double, max: Double) -> Double? {
        guard let raw = obj[key], !(raw is NSNull) else { return nil }
        var value: Double?
        if isJSONBool(raw) { value = nil }
        else if let n = raw as? NSNumber { value = n.doubleValue }
        else if let s = raw as? String, let d = Double(s.replacingOccurrences(of: ",", with: ".")) { value = d }
        guard let v = value else { error(join(path, key), "Sayı olmalı."); return nil }
        if v < min || v > max { error(join(path, key), "\(fmt(min)) ile \(fmt(max)) arasında olmalı (bulunan: \(fmt(v)))."); return nil }
        return v
    }

    mutating func stringArray(_ obj: [String: Any], _ key: String, path: String) -> [String] {
        guard let raw = obj[key], !(raw is NSNull) else { return [] }
        if let s = raw as? String { return [s] }
        guard let arr = raw as? [Any] else { error(join(path, key), "Metin dizisi olmalı."); return [] }
        var out: [String] = []
        for (i, item) in arr.enumerated() {
            if let s = item as? String { out.append(s.trimmingCharacters(in: .whitespaces)) }
            else { error("\(join(path, key))[\(i)]", "Metin olmalı.") }
        }
        return out
    }

    func join(_ path: String, _ key: String) -> String { path.isEmpty ? key : "\(path).\(key)" }
    func fmt(_ d: Double) -> String { d.rounded() == d ? String(Int(d)) : String(d) }

    mutating func checkUnknownKeys(_ obj: [String: Any], known: Set<String>, path: String) {
        for key in obj.keys.sorted() where !known.contains(key) {
            warn(join(path, key), "Bilinmeyen alan; yok sayılacak.")
        }
    }

    mutating func checkId(_ id: String, path: String) {
        if !ProgramSchema.isValidId(id) {
            error(path, "\"\(id)\" geçersiz. Yalnızca küçük harf, rakam, _ - . kullanın ve harf/rakamla başlayın (ör. machine_chest_press).")
        }
    }

    // MARK: Program

    mutating func program(_ obj: [String: Any]) -> ProgramDraft? {
        checkUnknownKeys(obj, known: ProgramSchema.knownTopLevelKeys, path: "")

        let schemaVersion = string(obj, "schema_version", path: "", required: true) ?? ""
        if !schemaVersion.isEmpty {
            let major = Int(schemaVersion.split(separator: ".").first ?? "") ?? -1
            if major != ProgramSchema.supportedMajor {
                error("schema_version", "Desteklenmeyen şema sürümü \"\(schemaVersion)\". Bu uygulama \(ProgramSchema.supportedMajor).x sürümlerini okur.")
            } else if !ProgramSchema.knownVersions.contains(schemaVersion) {
                warn("schema_version", "\(schemaVersion) sürümü \(ProgramSchema.currentVersion) ile uyumlu kabul edildi; tanınmayan alanlar yok sayılır.")
            }
        }

        let programId = string(obj, "program_id", path: "", required: true) ?? ""
        if !programId.isEmpty { checkId(programId, path: "program_id") }
        let version = int(obj, "program_version", path: "", required: true, min: 1, max: 100_000) ?? 1
        let name = string(obj, "name", path: "", required: true) ?? ""
        let description = string(obj, "description", path: "", required: false) ?? ""

        var dMin: Int?, dMax: Int?
        if let dpw = obj["days_per_week"], !(dpw is NSNull) {
            if let d = dpw as? [String: Any] {
                dMin = int(d, "min", path: "days_per_week", required: false, min: 1, max: 7)
                dMax = int(d, "max", path: "days_per_week", required: false, min: 1, max: 7)
                if let a = dMin, let b = dMax, a > b { error("days_per_week", "min, max değerinden büyük olamaz.") }
            } else if let n = dpw as? NSNumber, !isJSONBool(dpw) {
                dMin = n.intValue; dMax = n.intValue
            } else {
                error("days_per_week", "{ \"min\": 2, \"max\": 3 } biçiminde olmalı.")
            }
        }

        var rotation = string(obj, "rotation", path: "", required: false)?.lowercased() ?? "sequential"
        if rotation != "sequential" {
            warn("rotation", "Yalnızca \"sequential\" destekleniyor; sıralı rotasyon kullanılacak.")
            rotation = "sequential"
        }

        var unit = string(obj, "weight_unit", path: "", required: false)?.lowercased() ?? "kg"
        if unit != "kg" && unit != "lb" {
            error("weight_unit", "\"kg\" veya \"lb\" olmalı.")
            unit = "kg"
        }
        self.unit = WeightUnit(rawValue: unit) ?? .kg

        var category = ProgramCategory.gym
        if let raw = string(obj, "category", path: "", required: false) {
            if let c = ProgramCategory.parse(raw) { category = c }
            else { warn("category", "Bilinmeyen kategori \"\(raw)\"; \"gym\" kullanılacak. Geçerli: gym, home.") }
        }
        let routineType = string(obj, "routine_type", path: "", required: false)?.lowercased() ?? ""

        // Kütüphane (isteğe bağlı): alternatif hareketlerin tam tanımı için
        var definitions: [String: DraftExerciseDefinition] = [:]
        var definitionOrder: [String] = []
        func addDefinition(_ def: DraftExerciseDefinition, path: String, mutating v: inout Validator) {
            if let existing = definitions[def.exerciseId] {
                var merged = existing
                if !existing.nameExplicit && def.nameExplicit { merged.name = def.name; merged.nameExplicit = true }
                else if existing.nameExplicit && def.nameExplicit && existing.name != def.name {
                    v.warn(path, "\"\(def.exerciseId)\" farklı isimlerle tanımlanmış (\"\(existing.name)\" / \"\(def.name)\"). İlk isim kullanılacak.")
                }
                if merged.muscleGroup.isEmpty { merged.muscleGroup = def.muscleGroup }
                if !existing.equipmentExplicit && def.equipmentExplicit { merged.equipment = def.equipment; merged.equipmentExplicit = true }
                if merged.secondaryMuscles.isEmpty { merged.secondaryMuscles = def.secondaryMuscles }
                definitions[def.exerciseId] = merged
            } else {
                definitions[def.exerciseId] = def
                definitionOrder.append(def.exerciseId)
            }
        }

        if let lib = obj["exercise_library"], !(lib is NSNull) {
            if let arr = lib as? [Any] {
                for (i, item) in arr.enumerated() {
                    let p = "exercise_library[\(i)]"
                    guard let o = item as? [String: Any] else { error(p, "Nesne olmalı."); continue }
                    if let def = libraryDefinition(o, path: p) { addDefinition(def, path: p, mutating: &self) }
                }
            } else {
                error("exercise_library", "Dizi olmalı.")
            }
        }

        var workouts: [DraftWorkout] = []
        var alternativeRefs: [(id: String, path: String)] = []
        if let raw = obj["workouts"], !(raw is NSNull) {
            if let arr = raw as? [Any] {
                if arr.isEmpty { error("workouts", "En az bir antrenman günü olmalı.") }
                var seenIds = Set<String>()
                for (i, item) in arr.enumerated() {
                    let p = "workouts[\(i)]"
                    guard let o = item as? [String: Any] else { error(p, "Nesne olmalı."); continue }
                    guard let w = workout(o, path: p, index: i) else { continue }
                    if seenIds.contains(w.id.lowercased()) { error("\(p).id", "\"\(w.id)\" antrenman kimliği birden fazla kez kullanılmış.") }
                    seenIds.insert(w.id.lowercased())
                    for (j, ex) in w.exercises.enumerated() {
                        let ep = "\(p).exercises[\(j)]"
                        addDefinition(DraftExerciseDefinition(exerciseId: ex.exerciseId, name: ex.name, muscleGroup: ex.muscleGroup,
                                                              secondaryMuscles: ex.secondaryMuscles, equipment: ex.equipment,
                                                              equipmentExplicit: explicitEquipment(o, j),
                                                              nameExplicit: true), path: ep, mutating: &self)
                        for alt in ex.alternatives { alternativeRefs.append((alt, "\(ep).alternatives")) }
                    }
                    workouts.append(w)
                }
            } else {
                error("workouts", "Dizi olmalı.")
            }
        } else {
            error("workouts", "Zorunlu alan eksik.")
        }

        for (def, p) in inlineAlternativeDefinitions { addDefinition(def, path: p, mutating: &self) }
        // Alternatif hareketler: kütüphanede ya da programda tanımlı değilse id'den isim üret
        for ref in alternativeRefs where definitions[ref.id] == nil {
            addDefinition(DraftExerciseDefinition(exerciseId: ref.id, name: Self.humanize(ref.id), muscleGroup: "",
                                                  secondaryMuscles: [], equipment: Equipment.infer(fromExerciseId: ref.id),
                                                  equipmentExplicit: false, nameExplicit: false), path: ref.path, mutating: &self)
        }
        // Alternatifin kas grubu bilinmiyorsa, ilgili ana hareketin kas grubunu devral
        for w in workouts {
            for ex in w.exercises {
                for alt in ex.alternatives where definitions[alt]?.muscleGroup.isEmpty == true {
                    definitions[alt]?.muscleGroup = ex.muscleGroup
                }
            }
        }

        let draft = ProgramDraft(schemaVersion: schemaVersion, programId: programId, programVersion: version, name: name,
                                 description: description, daysPerWeekMin: dMin, daysPerWeekMax: dMax,
                                 rotation: rotation, weightUnit: unit, workouts: workouts,
                                 exerciseDefinitions: definitionOrder.compactMap { definitions[$0] },
                                 category: category.rawValue, routineType: routineType)
        return draft
    }

    /// Ham workout nesnesinde j. hareketin equipment alanı açıkça yazılmış mı?
    func explicitEquipment(_ workoutObj: [String: Any], _ j: Int) -> Bool {
        guard let arr = workoutObj["exercises"] as? [Any], j < arr.count, let o = arr[j] as? [String: Any] else { return false }
        return Equipment.parse(o["equipment"] as? String) != nil
    }

    mutating func libraryDefinition(_ o: [String: Any], path: String) -> DraftExerciseDefinition? {
        guard let id = string(o, "exercise_id", path: path, required: true) else { return nil }
        checkId(id, path: "\(path).exercise_id")
        let name = string(o, "name", path: path, required: true) ?? Self.humanize(id)
        let muscle = string(o, "muscle_group", path: path, required: false) ?? ""
        let secondary = stringArray(o, "secondary_muscles", path: path)
        let eqRaw = string(o, "equipment", path: path, required: false)
        let eq = Equipment.parse(eqRaw)
        if eqRaw != nil && eq == nil { warn("\(path).equipment", "Bilinmeyen ekipman \"\(eqRaw!)\"; tahmin edilecek.") }
        return DraftExerciseDefinition(exerciseId: id, name: name, muscleGroup: muscle, secondaryMuscles: secondary,
                                       equipment: eq ?? Equipment.infer(fromExerciseId: id), equipmentExplicit: eq != nil, nameExplicit: true)
    }

    /// Alternatif obje biçimi: isim zorunlu değil.
    mutating func libraryDefinitionLenient(_ o: [String: Any], path: String) -> DraftExerciseDefinition? {
        guard let id = string(o, "exercise_id", path: path, required: true) else { return nil }
        checkId(id, path: "\(path).exercise_id")
        let name = string(o, "name", path: path, required: false)
        let muscle = string(o, "muscle_group", path: path, required: false) ?? ""
        let eq = Equipment.parse(string(o, "equipment", path: path, required: false))
        return DraftExerciseDefinition(exerciseId: id, name: name ?? Self.humanize(id), muscleGroup: muscle, secondaryMuscles: [],
                                       equipment: eq ?? Equipment.infer(fromExerciseId: id), equipmentExplicit: eq != nil, nameExplicit: name != nil)
    }

    mutating func workout(_ o: [String: Any], path: String, index: Int) -> DraftWorkout? {
        checkUnknownKeys(o, known: ProgramSchema.knownWorkoutKeys, path: path)
        let errorCountBefore = errors.count
        let id = string(o, "id", path: path, required: true) ?? ""
        if id.count > 32 { error("\(path).id", "En fazla 32 karakter olmalı.") }
        let name = string(o, "name", path: path, required: false) ?? (id.isEmpty ? "Antrenman \(index + 1)" : "Antrenman \(id)")
        let notes = string(o, "notes", path: path, required: false) ?? ""

        var exercises: [DraftExercise] = []
        if let raw = o["exercises"], !(raw is NSNull) {
            if let arr = raw as? [Any] {
                if arr.isEmpty { error("\(path).exercises", "En az bir hareket olmalı.") }
                var seenEntries = Set<String>()
                var seenExercise = Set<String>()
                for (j, item) in arr.enumerated() {
                    let p = "\(path).exercises[\(j)]"
                    guard let eo = item as? [String: Any] else { error(p, "Nesne olmalı."); continue }
                    guard let ex = exercise(eo, path: p, workoutId: id, index: j) else { continue }
                    if seenEntries.contains(ex.entryId) { error("\(p).entry_id", "\"\(ex.entryId)\" bu antrenmanda birden fazla kez kullanılmış.") }
                    seenEntries.insert(ex.entryId)
                    if seenExercise.contains(ex.exerciseId) { warn("\(p).exercise_id", "\"\(ex.exerciseId)\" bu antrenmanda birden fazla kez var.") }
                    seenExercise.insert(ex.exerciseId)
                    exercises.append(ex)
                }
            } else {
                error("\(path).exercises", "Dizi olmalı.")
            }
        } else {
            error("\(path).exercises", "Zorunlu alan eksik.")
        }
        _ = errorCountBefore
        guard !id.isEmpty else { return nil }
        return DraftWorkout(id: id, name: name, notes: notes, exercises: exercises)
    }

    mutating func exercise(_ o: [String: Any], path: String, workoutId: String, index: Int) -> DraftExercise? {
        checkUnknownKeys(o, known: ProgramSchema.knownExerciseKeys, path: path)
        let before = errors.count

        let exerciseId = string(o, "exercise_id", path: path, required: true) ?? ""
        if !exerciseId.isEmpty { checkId(exerciseId, path: "\(path).exercise_id") }
        let name = string(o, "name", path: path, required: true) ?? ""

        var entryId = string(o, "entry_id", path: path, required: false) ?? ""
        if entryId.isEmpty {
            entryId = "\(workoutId.lowercased())_\(exerciseId)"
        } else {
            checkId(entryId, path: "\(path).entry_id")
        }

        let sets = int(o, "sets", path: path, required: true, min: 1, max: 20) ?? 1
        let warmups = int(o, "warmup_sets", path: path, required: false, min: 0, max: 10) ?? 0

        var tracking = TrackingType.reps
        if let raw = string(o, "tracking", path: path, required: false) {
            if let t = TrackingType.parse(raw) { tracking = t }
            else { error("\(path).tracking", "\"reps\" veya \"time\" olmalı (bulunan: \(raw)).") }
        } else if o["duration_seconds"] != nil || o["duration_seconds_min"] != nil || o["duration_seconds_max"] != nil,
                  o["reps_min"] == nil, o["reps"] == nil {
            tracking = .time
        }
        let perSide: Bool = {
            guard let raw = o["per_side"], !(raw is NSNull) else { return false }
            if isJSONBool(raw), let b = raw as? Bool { return b }
            if let n = raw as? NSNumber { return n.intValue != 0 }
            return false
        }()

        var durationMin: Int?
        var durationMax: Int?
        if o["duration_seconds_min"] != nil || o["duration_seconds_max"] != nil {
            durationMin = int(o, "duration_seconds_min", path: path, required: false, min: 1, max: 3600)
            durationMax = int(o, "duration_seconds_max", path: path, required: false, min: 1, max: 3600)
            if durationMin == nil { durationMin = durationMax }
            if durationMax == nil { durationMax = durationMin }
        } else if o["duration_seconds"] != nil {
            durationMin = int(o, "duration_seconds", path: path, required: false, min: 1, max: 3600)
            durationMax = durationMin
        }
        if let a = durationMin, let b = durationMax, a > b {
            error("\(path).duration_seconds_max", "duration_seconds_max (\(b)) duration_seconds_min (\(a)) değerinden küçük olamaz.")
        }
        if tracking == .time && durationMin == nil {
            error("\(path).duration_seconds", "Süre bazlı hareket için duration_seconds (veya duration_seconds_min/max) gerekli.")
        }

        let targetWeight = double(o, "target_weight", path: path, min: 0, max: 2000).map { unit.toKg($0) }

        var repsMin: Int?
        var repsMax: Int?
        if tracking == .time {
            repsMin = 0; repsMax = 0
        } else if o["reps_min"] != nil || o["reps_max"] != nil {
            repsMin = int(o, "reps_min", path: path, required: true, min: 1, max: 200)
            repsMax = int(o, "reps_max", path: path, required: true, min: 1, max: 200)
        } else if let r = o["reps"], !(r is NSNull) {
            if let s = r as? String, s.contains("-") {
                let parts = s.split(separator: "-").map { Int($0.trimmingCharacters(in: .whitespaces)) }
                if parts.count == 2, let a = parts[0], let b = parts[1] { repsMin = a; repsMax = b }
                else { error("\(path).reps", "\"8-12\" biçiminde olmalı.") }
            } else if let single = int(o, "reps", path: path, required: true, min: 1, max: 200) {
                repsMin = single; repsMax = single
            }
        } else {
            error("\(path).reps_min", "Zorunlu alan eksik (reps_min ve reps_max girin).")
        }
        if let a = repsMin, let b = repsMax, a > b {
            error("\(path).reps_max", "reps_max (\(b)) reps_min (\(a)) değerinden küçük olamaz.")
        }

        var rest = int(o, "rest_seconds", path: path, required: false, min: 0, max: 900)
        if o["rest_seconds"] == nil {
            warn("\(path).rest_seconds", "Belirtilmemiş; 90 sn kullanılacak.")
            rest = 90
        }
        let rir = double(o, "target_rir", path: path, min: 0, max: 10)

        let muscle = string(o, "muscle_group", path: path, required: false) ?? ""
        if muscle.isEmpty { warn("\(path).muscle_group", "Belirtilmemiş; kas grubu istatistiklerinde \"Diğer\" görünecek.") }
        let secondary = stringArray(o, "secondary_muscles", path: path)

        let eqRaw = string(o, "equipment", path: path, required: false)
        let eqParsed = Equipment.parse(eqRaw)
        if let eqRaw, eqParsed == nil { warn("\(path).equipment", "Bilinmeyen ekipman \"\(eqRaw)\"; exercise_id'den tahmin edilecek.") }
        let equipment = eqParsed ?? Equipment.infer(fromExerciseId: exerciseId)

        var alternatives: [String] = []
        if let raw = o["alternatives"], !(raw is NSNull) {
            if let arr = raw as? [Any] {
                for (k, item) in arr.enumerated() {
                    let ap = "\(path).alternatives[\(k)]"
                    if let s = item as? String {
                        let t = s.trimmingCharacters(in: .whitespaces)
                        checkId(t, path: ap)
                        if t == exerciseId { warn(ap, "Hareket kendisinin alternatifi olamaz; yok sayıldı.") }
                        else if !alternatives.contains(t) { alternatives.append(t) }
                    } else if let ao = item as? [String: Any] {
                        // { "exercise_id": "...", "name": "..." } biçimi de desteklenir
                        if let def = libraryDefinitionLenient(ao, path: ap) {
                            if !alternatives.contains(def.exerciseId) && def.exerciseId != exerciseId { alternatives.append(def.exerciseId) }
                            inlineAlternativeDefinitions.append((def, ap))
                        }
                    } else {
                        error(ap, "Metin (exercise_id) olmalı.")
                    }
                }
            } else {
                error("\(path).alternatives", "exercise_id dizisi olmalı, ör. [\"dumbbell_bench_press\"].")
            }
        }

        let notes = string(o, "notes", path: path, required: false) ?? ""

        guard errors.count == before else { return nil }
        return DraftExercise(entryId: entryId, exerciseId: exerciseId, name: name, sets: sets, warmupSets: warmups,
                             repsMin: repsMin ?? 0, repsMax: repsMax ?? 0, restSeconds: rest ?? 90, targetRIR: rir,
                             muscleGroup: muscle, secondaryMuscles: secondary, equipment: equipment,
                             alternatives: alternatives, notes: notes, tracking: tracking, perSide: perSide,
                             durationMin: durationMin, durationMax: durationMax, targetWeight: targetWeight)
    }

    static func humanize(_ id: String) -> String {
        id.split(whereSeparator: { $0 == "_" || $0 == "-" || $0 == "." })
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }
}

// MARK: - Export (JSON üretimi)

/// JSON export için şemaya birebir uyan Encodable yapı.
public struct ProgramDocument: Codable, Equatable {
    public var schema_version: String
    public var program_id: String
    public var program_version: Int
    public var name: String
    public var description: String?
    public var category: String?
    public var routine_type: String?
    public var days_per_week: DaysPerWeek?
    public var rotation: String
    public var weight_unit: String
    public var exercise_library: [LibraryEntry]?
    public var workouts: [Workout]

    public struct DaysPerWeek: Codable, Equatable { public var min: Int?; public var max: Int? }

    public struct LibraryEntry: Codable, Equatable {
        public var exercise_id: String
        public var name: String
        public var muscle_group: String?
        public var equipment: String?
    }

    public struct Workout: Codable, Equatable {
        public var id: String
        public var name: String
        public var notes: String?
        public var exercises: [Exercise]
    }

    public struct Exercise: Codable, Equatable {
        public var exercise_id: String
        public var entry_id: String?
        public var name: String
        public var tracking: String?
        public var sets: Int
        public var warmup_sets: Int?
        public var reps_min: Int?
        public var reps_max: Int?
        public var duration_seconds_min: Int?
        public var duration_seconds_max: Int?
        public var per_side: Bool?
        public var rest_seconds: Int
        public var target_rir: Double?
        public var target_weight: Double?
        public var muscle_group: String?
        public var secondary_muscles: [String]?
        public var equipment: String?
        public var alternatives: [String]?
        public var notes: String?
    }

    public init(draft: ProgramDraft) {
        schema_version = ProgramSchema.currentVersion
        program_id = draft.programId
        program_version = draft.programVersion
        name = draft.name
        description = draft.description.isEmpty ? nil : draft.description
        category = draft.category == ProgramCategory.gym.rawValue ? nil : draft.category
        routine_type = draft.routineType.isEmpty ? nil : draft.routineType
        days_per_week = (draft.daysPerWeekMin == nil && draft.daysPerWeekMax == nil) ? nil : DaysPerWeek(min: draft.daysPerWeekMin, max: draft.daysPerWeekMax)
        rotation = draft.rotation
        weight_unit = draft.weightUnit
        let unit = WeightUnit(rawValue: draft.weightUnit) ?? .kg
        let mainIds = Set(draft.workouts.flatMap { $0.exercises.map(\.exerciseId) })
        let lib = draft.exerciseDefinitions.filter { !mainIds.contains($0.exerciseId) }
        exercise_library = lib.isEmpty ? nil : lib.map {
            LibraryEntry(exercise_id: $0.exerciseId, name: $0.name, muscle_group: $0.muscleGroup.isEmpty ? nil : $0.muscleGroup, equipment: $0.equipment.rawValue)
        }
        workouts = draft.workouts.map { w in
            Workout(id: w.id, name: w.name, notes: w.notes.isEmpty ? nil : w.notes, exercises: w.exercises.map { e in
                let timed = e.tracking == .time
                return Exercise(exercise_id: e.exerciseId, entry_id: e.entryId, name: e.name,
                                tracking: timed ? TrackingType.time.rawValue : nil, sets: e.sets,
                                warmup_sets: e.warmupSets > 0 ? e.warmupSets : nil,
                                reps_min: timed ? nil : e.repsMin, reps_max: timed ? nil : e.repsMax,
                                duration_seconds_min: timed ? e.durationMin : nil, duration_seconds_max: timed ? e.durationMax : nil,
                                per_side: e.perSide ? true : nil,
                                rest_seconds: e.restSeconds, target_rir: e.targetRIR,
                                target_weight: e.targetWeight.map { UnitFormat.roundForDisplay(unit.fromKg($0)) },
                                muscle_group: e.muscleGroup.isEmpty ? nil : e.muscleGroup,
                                secondary_muscles: e.secondaryMuscles.isEmpty ? nil : e.secondaryMuscles,
                                equipment: e.equipment.rawValue,
                                alternatives: e.alternatives.isEmpty ? nil : e.alternatives,
                                notes: e.notes.isEmpty ? nil : e.notes)
            })
        }
    }

    public func jsonString() throws -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        let data = try enc.encode(self)
        return String(decoding: data, as: UTF8.self)
    }
}

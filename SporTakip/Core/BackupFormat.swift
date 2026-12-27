import Foundation

/// Tam yedek dosyası. Veritabanı modellerinden bağımsız, versiyonlu bir format.
public struct BackupFile: Codable {
    public static let formatName = "sportakip-backup"
    /// v2: ekipman profili, ev rutinleri, set süreleri, süre/taraf bazlı takip
    /// v3: kullanıcı profili, manuel adımlar, aktiviteler (v1/v2 dosyaları okunmaya devam eder).
    /// Apple Health verisi yedeğe yazılmaz; yalnızca kullanıcının girdiği veriler.
    public static let currentFormatVersion = 3

    public var format: String = BackupFile.formatName
    public var formatVersion: Int = BackupFile.currentFormatVersion
    public var exportedAt: Date
    public var exercises: [ExerciseDTO]
    public var programs: [ProgramDTO]
    public var sessions: [SessionDTO]
    public var measurements: [MeasurementDTO]
    // v3
    public var profile: ProfileDTO?
    public var manualSteps: [ManualStepDTO]?
    public var activities: [ActivityDTO]?

    public init(exportedAt: Date, exercises: [ExerciseDTO], programs: [ProgramDTO], sessions: [SessionDTO], measurements: [MeasurementDTO],
                profile: ProfileDTO? = nil, manualSteps: [ManualStepDTO]? = nil, activities: [ActivityDTO]? = nil) {
        self.exportedAt = exportedAt; self.exercises = exercises; self.programs = programs; self.sessions = sessions; self.measurements = measurements
        self.profile = profile; self.manualSteps = manualSteps; self.activities = activities
    }

    public struct ProfileDTO: Codable, Equatable {
        public var age: Int
        public var sex: String
        public var heightCm: Double
        public var weightKg: Double
        public var waistCm: Double?
        public var activityLevel: String
        public var occupation: String
        public var goal: String
        public var trainingDaysText: String
        public var calorieAdjustment: Double
        public var adjustmentUpdatedAt: Date?
        public var healthKitEnabled: Bool
        public var favoriteKinds: [String]
    }

    public struct ManualStepDTO: Codable, Equatable {
        public var uid: UUID
        public var date: Date
        public var steps: Int
        public var source: String
        public var minutes: Int?
        public var note: String
        /// "movement" | "exercise" (eski yedeklerde yok → movement)
        public var category: String?
        public var startTime: Date?

        public init(uid: UUID, date: Date, steps: Int, source: String, minutes: Int?, note: String,
                    category: String? = nil, startTime: Date? = nil) {
            self.uid = uid; self.date = date; self.steps = steps; self.source = source; self.minutes = minutes; self.note = note
            self.category = category; self.startTime = startTime
        }
    }

    public struct ActivityDTO: Codable, Equatable {
        public var uid: UUID
        public var date: Date
        public var startTime: Date?
        public var minutes: Int
        public var kind: String
        public var intensity: String
        public var kcalOverride: Double?
        public var deviceWorn: Bool
        public var isPlanned: Bool
        public var note: String
        public var source: String
        public var sessionUID: UUID?
        public var estimatedKcal: Double?
        public var estimateNote: String
    }

    public struct ExerciseDTO: Codable {
        public var exerciseId: String
        public var name: String
        public var muscleGroup: String
        public var secondaryMuscles: [String]
        public var equipment: String
        public var notes: String
        public var isCustom: Bool
        public var createdAt: Date
        // v2
        public var incrementOverride: Double?
        public var availableWeights: [Double]?
        public var seatSettings: String?
        public var loadMode: String?
        public var formNotes: String?
        // v3
        /// Kullanıcının eklediği hareket fotoğrafı (base64 JPEG)
        public var imageBase64: String?
    }

    public struct ProgramDTO: Codable {
        public var uid: UUID
        public var programId: String
        public var name: String
        public var summary: String
        public var weightUnit: String
        public var daysMin: Int?
        public var daysMax: Int?
        public var isActive: Bool
        public var isArchived: Bool
        public var lastCompletedDayId: String?
        public var createdAt: Date
        public var updatedAt: Date
        public var versions: [VersionDTO]
        // v2
        public var category: String?
        public var routineType: String?
    }

    public struct VersionDTO: Codable {
        public var uid: UUID
        public var versionNumber: Int
        public var declaredVersion: Int
        public var importedAt: Date
        public var isCurrent: Bool
        public var sourceJSON: String
        public var days: [DayDTO]
    }

    public struct DayDTO: Codable {
        public var dayId: String
        public var name: String
        public var order: Int
        public var notes: String
        public var exercises: [TemplateExerciseDTO]
    }

    public struct TemplateExerciseDTO: Codable {
        public var uid: UUID
        public var entryId: String
        public var exerciseId: String
        public var name: String
        public var order: Int
        public var sets: Int
        public var warmupSets: Int
        public var repsMin: Int
        public var repsMax: Int
        public var restSeconds: Int
        public var targetRIR: Double?
        public var muscleGroup: String
        public var alternatives: [String]
        public var notes: String
        // v2
        public var tracking: String?
        public var perSide: Bool?
        public var durationMin: Int?
        public var durationMax: Int?
        public var targetWeight: Double?
    }

    public struct SessionDTO: Codable {
        public var uid: UUID
        public var programUID: UUID?
        public var programId: String?
        public var programName: String
        public var programVersion: Int?
        public var dayId: String?
        public var dayName: String
        public var startedAt: Date
        public var endedAt: Date?
        public var notes: String
        public var exercises: [SessionExerciseDTO]
        // v2
        public var category: String?
    }

    public struct SessionExerciseDTO: Codable {
        public var uid: UUID
        public var order: Int
        public var exerciseId: String
        public var name: String
        public var muscleGroup: String
        public var equipment: String
        public var plannedSets: Int
        public var repsMin: Int
        public var repsMax: Int
        public var restSeconds: Int
        public var targetRIR: Double?
        public var templateEntryId: String?
        public var alternatives: [String]
        public var replacedExerciseId: String?
        public var notes: String
        public var sets: [SetDTO]
        // v2
        public var tracking: String?
        public var perSide: Bool?
        public var durationMin: Int?
        public var durationMax: Int?
        public var targetWeight: Double?
        public var loadMode: String?
        public var equipmentSnapshot: String?
    }

    public struct SetDTO: Codable {
        public var uid: UUID
        public var order: Int
        public var kind: String
        public var weight: Double?
        public var reps: Int?
        public var rir: Double?
        public var isCompleted: Bool
        public var completedAt: Date?
        // v2
        public var startedAt: Date?
        public var durationSeconds: Int?
        public var repsLeft: Int?
        public var repsRight: Int?
    }

    public struct MeasurementDTO: Codable {
        public var uid: UUID
        public var date: Date
        public var bodyWeight: Double?
        public var waist: Double?
        public var note: String
    }

    public static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    public static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    public enum BackupError: LocalizedError {
        case notABackup
        case unsupportedVersion(Int)
        case corrupt(String)

        public var errorDescription: String? {
            switch self {
            case .notABackup: return "Bu dosya bir SporTakip yedeği değil."
            case .unsupportedVersion(let v): return "Yedek formatı sürümü (\(v)) bu uygulama sürümünden yeni. Uygulamayı güncelleyin."
            case .corrupt(let d): return "Yedek dosyası okunamadı: \(d)"
            }
        }
    }

    /// Yedeği çözümler ve doğrular. Hata durumunda hiçbir veri değişmez.
    public static func decode(_ data: Data) throws -> BackupFile {
        struct Header: Decodable { var format: String?; var formatVersion: Int? }
        guard let header = try? decoder().decode(Header.self, from: data), header.format == formatName else {
            throw BackupError.notABackup
        }
        if let v = header.formatVersion, v > currentFormatVersion { throw BackupError.unsupportedVersion(v) }
        do {
            return try decoder().decode(BackupFile.self, from: data)
        } catch let DecodingError.keyNotFound(key, ctx) {
            throw BackupError.corrupt("\(ctx.codingPath.map(\.stringValue).joined(separator: ".")).\(key.stringValue) eksik")
        } catch let DecodingError.typeMismatch(_, ctx) {
            throw BackupError.corrupt("\(ctx.codingPath.map(\.stringValue).joined(separator: ".")) tipi hatalı")
        } catch {
            throw BackupError.corrupt(error.localizedDescription)
        }
    }
}

/// ChatGPT'ye analiz için gönderilecek performans özeti.
public struct PerformanceExport: Codable {
    public var export_type = "performance_summary"
    public var schema_version = "1.3"
    public var generated_at: String
    public var period_days: Int
    public var weight_unit: String
    public var active_program: ProgramDocument?
    public var next_workout_id: String?
    public var sessions: [Session]
    public var exercise_summaries: [ExerciseSummary]
    public var body_measurements: [Measurement]
    // 1.2 – yalnızca kullanıcı "aktivite ve enerji verilerini ekle" seçeneğini açarsa
    public var profile: Profile?
    public var daily_activity: [DailyActivity]?
    public var weekly_averages: [WeeklyAverage]?
    public var energy_model: EnergyModel?

    public struct Profile: Codable {
        public var age: Int
        public var sex: String
        public var height_cm: Double
        public var weight_kg: Double
        public var waist_cm: Double?
        public var occupation: String
        public var activity_level: String
        public var training_days_per_week: String
        public var goal: String
        public var bmr_kcal: Int
        public var approved_calorie_adjustment: Int
    }

    public struct DailyActivity: Codable {
        public var date: String
        public var day_complete: Bool
        public var health_steps: Int?
        public var manual_steps_estimated: Int
        public var total_steps_estimated: Int?
        public var health_active_energy_kcal: Int?
        public var health_resting_energy_kcal: Int?
        public var sleep_hours: Double?
        public var activities: [Activity]
        public var energy_method: String
        public var estimated_tdee_kcal: Int
        public var calorie_target_kcal: Int
        public var target_deficit_kcal: Int
        public var body_weight_kg: Double?
        public var waist_cm: Double?
    }

    public struct Activity: Codable {
        public var type: String
        public var name: String
        public var minutes: Int
        public var intensity: String?
        public var kcal: Int
        public var kcal_source: String
        public var counted: String
        public var planned: Bool?
        public var start_time: String?
    }

    public struct WeeklyAverage: Codable {
        public var week_start: String
        public var days_with_data: Int
        public var avg_total_steps: Int?
        public var avg_estimated_tdee_kcal: Int
        public var avg_calorie_target_kcal: Int
        public var training_days: Int
        public var activity_minutes: Int
    }

    public struct EnergyModel: Codable {
        public var note: String
        public var data_sources: [String]
        public var rules: [String]
        public var trend: String?
    }

    public struct Session: Codable {
        public var date: String
        public var workout_id: String?
        public var workout_name: String
        public var program_version: Int?
        public var duration_minutes: Int?
        public var exercises: [Exercise]
        // 1.1
        public var category: String?
        public var started_at: String?
        public var ended_at: String?
        public var planned_sets: Int?
        public var completed_sets: Int?
        public var skipped_sets: Int?
        /// Yalnızca gerçekten ölçülen süreler; ölçülmeyen aralıklar ayrı alanda
        public var timing: Timing?
    }

    public struct Timing: Codable {
        public var total_seconds: Int
        public var measured_set_seconds: Int
        public var measured_rest_seconds: Int
        public var measured_transition_seconds: Int
        public var unmeasured_gap_seconds: Int
        public var pause_seconds: Int
        public var measured_set_count: Int
        public var measured_rest_count: Int
        public var average_rest_seconds: Int?
        public var average_set_seconds: Int?
    }

    public struct EquipmentInfo: Codable {
        public var type: String
        public var load_mode: String?
        public var seat_settings: String?
        public var increment: Double?
        public var available_weights: [Double]?
        public var notes: String?
    }

    public struct Exercise: Codable {
        public var exercise_id: String
        public var name: String
        public var target: String
        public var substituted_for: String?
        public var sets: [SetRow]
        // 1.1
        public var tracking: String?
        public var per_side: Bool?
        public var planned_sets: Int?
        public var skipped_sets: Int?
        public var equipment: EquipmentInfo?
    }

    public struct SetRow: Codable {
        public var type: String
        public var weight: Double?
        public var reps: Int?
        public var rir: Double?
        // 1.1
        public var completed: Bool?
        public var reps_left: Int?
        public var reps_right: Int?
        public var duration_seconds: Int?
        public var started_at: String?
        public var completed_at: String?
        /// Ölçülen set süresi (set başlatıldıysa)
        public var set_seconds: Int?
        /// Önceki setin bitişinden bu setin başlangıcına ölçülen süre (set başlatıldıysa)
        public var rest_before_seconds: Int?
    }

    public struct ExerciseSummary: Codable {
        public var exercise_id: String
        public var name: String
        public var sessions_in_period: Int
        public var last_weight: Double?
        public var best_estimated_1rm: Double?
        public var heaviest_weight: Double?
        public var progression_note: String?
        // 1.1
        public var progression_decision: String?
        public var suggested_weight: Double?
        public var progression_reasons: [String]?
    }

    public struct Measurement: Codable {
        public var date: String
        public var body_weight: Double?
        public var waist_cm: Double?
    }

    public func jsonString() throws -> String {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        return String(decoding: try e.encode(self), as: UTF8.self)
    }
}

// MARK: - Tek antrenman dışa aktarımı

/// Geçmişteki tek bir antrenmanın analiz için dışa aktarımı. Uygulama hiçbir yere göndermez;
/// kullanıcı metni kopyalar veya dosya olarak paylaşır.
public struct SessionExport: Codable {
    public var export_type = "single_session"
    public var schema_version = "1.3"
    public var generated_at: String
    public var weight_unit: String
    public var session: PerformanceExport.Session
    public var totals: Totals
    /// O tarihteki (veya öncesindeki en yakın) vücut ağırlığı
    public var body_weight: Double?
    public var notes: String?
    public var exercise_analysis: [ExerciseAnalysis]

    public init(generated_at: String, weight_unit: String, session: PerformanceExport.Session, totals: Totals,
                body_weight: Double?, notes: String?, exercise_analysis: [ExerciseAnalysis]) {
        self.generated_at = generated_at; self.weight_unit = weight_unit; self.session = session
        self.totals = totals; self.body_weight = body_weight; self.notes = notes; self.exercise_analysis = exercise_analysis
    }

    public struct Totals: Codable {
        public var working_sets: Int
        public var warmup_sets: Int
        public var total_reps: Int
        public var volume: Double
        public init(working_sets: Int, warmup_sets: Int, total_reps: Int, volume: Double) {
            self.working_sets = working_sets; self.warmup_sets = warmup_sets; self.total_reps = total_reps; self.volume = volume
        }
    }

    /// Hareket bazında bu antrenman ile bir önceki kaydın karşılaştırması
    public struct ExerciseAnalysis: Codable {
        public var exercise_id: String
        public var name: String
        public var best_set: String?
        public var estimated_1rm: Double?
        public var volume: Double
        public var previous_date: String?
        public var previous_sets: [PerformanceExport.SetRow]?
        public var previous_estimated_1rm: Double?
        public var previous_volume: Double?
        /// Bu antrenmandan önceki en iyi tahmini 1RM (bütün geçmiş)
        public var prior_best_estimated_1rm: Double?
        public var is_estimated_1rm_record: Bool?
        /// Bu antrenmandaki performansa göre bir sonraki öneri
        public var next_suggestion: String?
        public var next_decision: String?
        public var next_suggested_weight: Double?
        public init(exercise_id: String, name: String, best_set: String? = nil, estimated_1rm: Double? = nil, volume: Double = 0,
                    previous_date: String? = nil, previous_sets: [PerformanceExport.SetRow]? = nil,
                    previous_estimated_1rm: Double? = nil, previous_volume: Double? = nil,
                    prior_best_estimated_1rm: Double? = nil, is_estimated_1rm_record: Bool? = nil,
                    next_suggestion: String? = nil, next_decision: String? = nil, next_suggested_weight: Double? = nil) {
            self.exercise_id = exercise_id; self.name = name; self.best_set = best_set; self.estimated_1rm = estimated_1rm
            self.volume = volume; self.previous_date = previous_date; self.previous_sets = previous_sets
            self.previous_estimated_1rm = previous_estimated_1rm; self.previous_volume = previous_volume
            self.prior_best_estimated_1rm = prior_best_estimated_1rm; self.is_estimated_1rm_record = is_estimated_1rm_record
            self.next_suggestion = next_suggestion; self.next_decision = next_decision; self.next_suggested_weight = next_suggested_weight
        }
    }

    public func jsonString() throws -> String {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        return String(decoding: try e.encode(self), as: UTF8.self)
    }
}

/// Tek antrenmanın set bazlı CSV tablosu (Numbers, Excel, Google Sheets, pandas).
/// Ayırıcı virgül, ondalık nokta; metin alanları tırnak içinde.
public enum SessionCSV {
    public static let header = ["date", "workout", "exercise_order", "exercise_id", "exercise", "substituted_for",
                                "set_no", "set_type", "completed", "weight", "weight_unit", "reps", "reps_left", "reps_right",
                                "duration_seconds", "rir", "estimated_1rm", "set_seconds", "rest_before_seconds", "target"]

    public static func make(_ s: PerformanceExport.Session, unit: String) -> String {
        var lines = [header.joined(separator: ",")]
        for (ei, e) in s.exercises.enumerated() {
            var working = 0, warmup = 0
            for st in e.sets {
                let no: String
                if st.type == "warmup" { warmup += 1; no = "W\(warmup)" } else { working += 1; no = "\(working)" }
                var e1rm: Double?
                if st.type != "warmup", st.completed != false, let w = st.weight, let r = st.reps, w > 0, r > 0 {
                    e1rm = (Metrics.estimatedOneRepMax(weight: w, reps: r) * 10).rounded() / 10
                }
                let cells: [String] = [
                    s.date, quote(s.workout_name), "\(ei + 1)", quote(e.exercise_id), quote(e.name), quote(e.substituted_for ?? ""),
                    no, st.type, (st.completed ?? true) ? "1" : "0", num(st.weight), unit, int(st.reps), int(st.reps_left),
                    int(st.reps_right), int(st.duration_seconds), num(st.rir), num(e1rm), int(st.set_seconds),
                    int(st.rest_before_seconds), quote(e.target),
                ]
                lines.append(cells.joined(separator: ","))
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func quote(_ s: String) -> String {
        guard s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == ";" }) else { return s }
        return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
    static func num(_ v: Double?) -> String {
        guard let v else { return "" }
        if v == v.rounded() { return String(Int(v)) }
        return String((v * 100).rounded() / 100)
    }
    static func int(_ v: Int?) -> String { v.map(String.init) ?? "" }
}

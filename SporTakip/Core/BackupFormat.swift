import Foundation

/// Tam yedek dosyası. Veritabanı modellerinden bağımsız, versiyonlu bir format.
public struct BackupFile: Codable {
    public static let formatName = "sportakip-backup"
    public static let currentFormatVersion = 1

    public var format: String = BackupFile.formatName
    public var formatVersion: Int = BackupFile.currentFormatVersion
    public var exportedAt: Date
    public var exercises: [ExerciseDTO]
    public var programs: [ProgramDTO]
    public var sessions: [SessionDTO]
    public var measurements: [MeasurementDTO]

    public init(exportedAt: Date, exercises: [ExerciseDTO], programs: [ProgramDTO], sessions: [SessionDTO], measurements: [MeasurementDTO]) {
        self.exportedAt = exportedAt; self.exercises = exercises; self.programs = programs; self.sessions = sessions; self.measurements = measurements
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
    public var schema_version = "1.0"
    public var generated_at: String
    public var period_days: Int
    public var weight_unit: String
    public var active_program: ProgramDocument?
    public var next_workout_id: String?
    public var sessions: [Session]
    public var exercise_summaries: [ExerciseSummary]
    public var body_measurements: [Measurement]

    public struct Session: Codable {
        public var date: String
        public var workout_id: String?
        public var workout_name: String
        public var program_version: Int?
        public var duration_minutes: Int?
        public var exercises: [Exercise]
    }

    public struct Exercise: Codable {
        public var exercise_id: String
        public var name: String
        public var target: String
        public var substituted_for: String?
        public var sets: [SetRow]
    }

    public struct SetRow: Codable {
        public var type: String
        public var weight: Double?
        public var reps: Int?
        public var rir: Double?
    }

    public struct ExerciseSummary: Codable {
        public var exercise_id: String
        public var name: String
        public var sessions_in_period: Int
        public var last_weight: Double?
        public var best_estimated_1rm: Double?
        public var heaviest_weight: Double?
        public var progression_note: String?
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

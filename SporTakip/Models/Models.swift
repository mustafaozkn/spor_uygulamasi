import Foundation
import SwiftData

// Veri modeli üç ayrı katmandan oluşur:
//  1. Exercise          → hareketin kalıcı kimliği (exercise_id) ve özellikleri
//  2. Program/Version/  → ChatGPT'den import edilen şablon. Her güncelleme yeni bir
//     WorkoutDay/          ProgramVersion oluşturur, eskiler arşivde kalır.
//     TemplateExercise
//  3. WorkoutSession/   → gerçekte yapılan antrenman. Şablona referans vermez; gerekli
//     SessionExercise/     bilgileri (isim, hedef tekrar vb.) kopyalayarak saklar. Bu yüzden
//     SetEntry             program değişse veya silinse bile geçmiş bozulmaz.
// Geçmiş, exercise_id üzerinden birleştirilir.

@Model
final class Exercise {
    /// Kalıcı ve benzersiz hareket kimliği (ör. machine_chest_press)
    @Attribute(.unique) var exerciseId: String
    var name: String
    var muscleGroup: String
    var secondaryMuscles: [String]
    var equipmentRaw: String
    var notes: String
    /// Kullanıcının uygulama içinde elle eklediği hareket
    var isCustom: Bool
    var createdAt: Date

    init(exerciseId: String, name: String, muscleGroup: String = "", secondaryMuscles: [String] = [],
         equipment: Equipment = .other, notes: String = "", isCustom: Bool = false, createdAt: Date = .now) {
        self.exerciseId = exerciseId
        self.name = name
        self.muscleGroup = muscleGroup
        self.secondaryMuscles = secondaryMuscles
        self.equipmentRaw = equipment.rawValue
        self.notes = notes
        self.isCustom = isCustom
        self.createdAt = createdAt
    }

    var equipment: Equipment {
        get { Equipment(rawValue: equipmentRaw) ?? .other }
        set { equipmentRaw = newValue.rawValue }
    }
}

@Model
final class Program {
    @Attribute(.unique) var uid: UUID
    /// JSON'daki program_id
    var programId: String
    var name: String
    var summary: String
    var weightUnit: String
    var daysMin: Int?
    var daysMax: Int?
    var isActive: Bool
    var isArchived: Bool
    /// Sıralı rotasyon için en son tamamlanan günün kimliği (A, B, C ...)
    var lastCompletedDayId: String?
    var createdAt: Date
    var updatedAt: Date
    @Relationship(deleteRule: .cascade, inverse: \ProgramVersion.program)
    var versions: [ProgramVersion] = []

    init(uid: UUID = UUID(), programId: String, name: String, summary: String = "", weightUnit: String = "kg",
         daysMin: Int? = nil, daysMax: Int? = nil, isActive: Bool = false, isArchived: Bool = false,
         lastCompletedDayId: String? = nil, createdAt: Date = .now, updatedAt: Date = .now) {
        self.uid = uid
        self.programId = programId
        self.name = name
        self.summary = summary
        self.weightUnit = weightUnit
        self.daysMin = daysMin
        self.daysMax = daysMax
        self.isActive = isActive
        self.isArchived = isArchived
        self.lastCompletedDayId = lastCompletedDayId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var currentVersion: ProgramVersion? {
        versions.first(where: \.isCurrent) ?? versions.max(by: { $0.versionNumber < $1.versionNumber })
    }

    var sortedVersions: [ProgramVersion] { versions.sorted { $0.versionNumber > $1.versionNumber } }

    var days: [WorkoutDay] { currentVersion?.sortedDays ?? [] }

    var nextDay: WorkoutDay? {
        let days = self.days
        guard let id = Rotation.nextDayId(dayIds: days.map(\.dayId), lastCompletedDayId: lastCompletedDayId) else { return nil }
        return days.first { $0.dayId == id }
    }

    var daysPerWeekText: String? {
        switch (daysMin, daysMax) {
        case let (a?, b?) where a != b: return "Haftada \(a)-\(b) gün"
        case let (a?, _): return "Haftada \(a) gün"
        case let (nil, b?): return "Haftada \(b) gün"
        default: return nil
        }
    }
}

@Model
final class ProgramVersion {
    @Attribute(.unique) var uid: UUID
    /// Uygulama içindeki sıra numarası (her zaman artar)
    var versionNumber: Int
    /// JSON'daki program_version değeri
    var declaredVersion: Int
    var importedAt: Date
    var isCurrent: Bool
    /// Import edilen orijinal JSON (arşiv)
    var sourceJSON: String
    var program: Program?
    @Relationship(deleteRule: .cascade, inverse: \WorkoutDay.version)
    var days: [WorkoutDay] = []

    init(uid: UUID = UUID(), versionNumber: Int, declaredVersion: Int, importedAt: Date = .now, isCurrent: Bool, sourceJSON: String) {
        self.uid = uid
        self.versionNumber = versionNumber
        self.declaredVersion = declaredVersion
        self.importedAt = importedAt
        self.isCurrent = isCurrent
        self.sourceJSON = sourceJSON
    }

    var sortedDays: [WorkoutDay] { days.sorted { $0.order < $1.order } }
}

@Model
final class WorkoutDay {
    var dayId: String
    var name: String
    var order: Int
    var notes: String
    var version: ProgramVersion?
    @Relationship(deleteRule: .cascade, inverse: \TemplateExercise.day)
    var exercises: [TemplateExercise] = []

    init(dayId: String, name: String, order: Int, notes: String = "") {
        self.dayId = dayId
        self.name = name
        self.order = order
        self.notes = notes
    }

    var sortedExercises: [TemplateExercise] { exercises.sorted { $0.order < $1.order } }
    var program: Program? { version?.program }
}

/// Programdaki hareket kaydı. Kendi kimliği (uid / entryId) kalıcı hareket kimliğinden
/// (exerciseId) ayrıdır; aynı hareket bir programda birden fazla kez yer alabilir.
@Model
final class TemplateExercise {
    @Attribute(.unique) var uid: UUID
    var entryId: String
    var exerciseId: String
    var name: String
    var order: Int
    var sets: Int
    var warmupSets: Int
    var repsMin: Int
    var repsMax: Int
    var restSeconds: Int
    var targetRIR: Double?
    var muscleGroup: String
    var alternatives: [String]
    var notes: String
    var day: WorkoutDay?

    init(uid: UUID = UUID(), entryId: String, exerciseId: String, name: String, order: Int, sets: Int, warmupSets: Int,
         repsMin: Int, repsMax: Int, restSeconds: Int, targetRIR: Double?, muscleGroup: String, alternatives: [String], notes: String) {
        self.uid = uid
        self.entryId = entryId
        self.exerciseId = exerciseId
        self.name = name
        self.order = order
        self.sets = sets
        self.warmupSets = warmupSets
        self.repsMin = repsMin
        self.repsMax = repsMax
        self.restSeconds = restSeconds
        self.targetRIR = targetRIR
        self.muscleGroup = muscleGroup
        self.alternatives = alternatives
        self.notes = notes
    }

    var repsText: String { repsMin == repsMax ? "\(repsMin)" : "\(repsMin)-\(repsMax)" }
}

@Model
final class WorkoutSession {
    @Attribute(.unique) var uid: UUID
    var programUID: UUID?
    var programId: String?
    var programName: String
    var programVersion: Int?
    var dayId: String?
    var dayName: String
    var startedAt: Date
    var endedAt: Date?
    var notes: String
    @Relationship(deleteRule: .cascade, inverse: \SessionExercise.session)
    var exercises: [SessionExercise] = []

    init(uid: UUID = UUID(), programUID: UUID?, programId: String?, programName: String, programVersion: Int?,
         dayId: String?, dayName: String, startedAt: Date = .now, endedAt: Date? = nil, notes: String = "") {
        self.uid = uid
        self.programUID = programUID
        self.programId = programId
        self.programName = programName
        self.programVersion = programVersion
        self.dayId = dayId
        self.dayName = dayName
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.notes = notes
    }

    var isFinished: Bool { endedAt != nil }
    var sortedExercises: [SessionExercise] { exercises.sorted { $0.order < $1.order } }
    var duration: TimeInterval { (endedAt ?? .now).timeIntervalSince(startedAt) }

    var completedWorkingSets: [SetEntry] { exercises.flatMap { $0.completedWorkingSets } }
    var totalVolume: Double { exercises.reduce(0) { $0 + $1.volume } }
    var totalReps: Int { completedWorkingSets.compactMap(\.reps).reduce(0, +) }

    var restIntervals: [TimeInterval] {
        Metrics.restIntervals(completionTimes: exercises.flatMap(\.sets).filter(\.isCompleted).compactMap(\.completedAt))
    }

    var averageRest: TimeInterval? {
        let r = restIntervals
        return r.isEmpty ? nil : r.reduce(0, +) / Double(r.count)
    }
}

@Model
final class SessionExercise {
    @Attribute(.unique) var uid: UUID
    var order: Int
    var exerciseId: String
    /// Antrenman anındaki isim (anlık kopya)
    var name: String
    var muscleGroup: String
    var equipmentRaw: String
    var plannedSets: Int
    var repsMin: Int
    var repsMax: Int
    var restSeconds: Int
    var targetRIR: Double?
    var templateEntryId: String?
    var alternatives: [String]
    /// Alternatifle değiştirildiyse orijinal hareketin exercise_id'si
    var replacedExerciseId: String?
    var notes: String
    var session: WorkoutSession?
    @Relationship(deleteRule: .cascade, inverse: \SetEntry.exercise)
    var sets: [SetEntry] = []

    init(uid: UUID = UUID(), order: Int, exerciseId: String, name: String, muscleGroup: String, equipment: Equipment,
         plannedSets: Int, repsMin: Int, repsMax: Int, restSeconds: Int, targetRIR: Double?, templateEntryId: String?,
         alternatives: [String], replacedExerciseId: String? = nil, notes: String = "") {
        self.uid = uid
        self.order = order
        self.exerciseId = exerciseId
        self.name = name
        self.muscleGroup = muscleGroup
        self.equipmentRaw = equipment.rawValue
        self.plannedSets = plannedSets
        self.repsMin = repsMin
        self.repsMax = repsMax
        self.restSeconds = restSeconds
        self.targetRIR = targetRIR
        self.templateEntryId = templateEntryId
        self.alternatives = alternatives
        self.replacedExerciseId = replacedExerciseId
        self.notes = notes
    }

    var equipment: Equipment {
        get { Equipment(rawValue: equipmentRaw) ?? .other }
        set { equipmentRaw = newValue.rawValue }
    }

    var sortedSets: [SetEntry] { sets.sorted { $0.order < $1.order } }
    var completedWorkingSets: [SetEntry] { sets.filter { $0.isCompleted && $0.kind == .working && ($0.reps ?? 0) > 0 } }
    var performedSets: [PerformedSet] { sortedSets.map(\.performed) }
    var volume: Double { equipment.countsTowardVolume ? Metrics.volume(performedSets) : 0 }
    var repsText: String { repsMin == repsMax ? "\(repsMin)" : "\(repsMin)-\(repsMax)" }
    var completedCount: Int { sets.filter { $0.isCompleted && $0.kind == .working }.count }
    var workingCount: Int { sets.filter { $0.kind == .working }.count }
    var nextOrder: Int { (sets.map(\.order).max() ?? -1) + 1 }
}

enum SetKind: String, CaseIterable, Codable {
    case warmup, working

    var label: String { self == .warmup ? "Isınma" : "Çalışma" }
}

@Model
final class SetEntry {
    @Attribute(.unique) var uid: UUID
    var order: Int
    var kindRaw: String
    var weight: Double?
    var reps: Int?
    var rir: Double?
    var isCompleted: Bool
    var completedAt: Date?
    var exercise: SessionExercise?

    init(uid: UUID = UUID(), order: Int, kind: SetKind, weight: Double? = nil, reps: Int? = nil, rir: Double? = nil,
         isCompleted: Bool = false, completedAt: Date? = nil) {
        self.uid = uid
        self.order = order
        self.kindRaw = kind.rawValue
        self.weight = weight
        self.reps = reps
        self.rir = rir
        self.isCompleted = isCompleted
        self.completedAt = completedAt
    }

    var kind: SetKind {
        get { SetKind(rawValue: kindRaw) ?? .working }
        set { kindRaw = newValue.rawValue }
    }

    var performed: PerformedSet {
        PerformedSet(weight: weight, reps: reps, rir: rir, isWarmup: kind == .warmup, isCompleted: isCompleted)
    }

    var hasData: Bool { weight != nil || reps != nil || rir != nil }
}

@Model
final class BodyMeasurement {
    @Attribute(.unique) var uid: UUID
    var date: Date
    var bodyWeight: Double?
    var waist: Double?
    var note: String

    init(uid: UUID = UUID(), date: Date = .now, bodyWeight: Double? = nil, waist: Double? = nil, note: String = "") {
        self.uid = uid
        self.date = date
        self.bodyWeight = bodyWeight
        self.waist = waist
        self.note = note
    }
}

enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        Exercise.self, Program.self, ProgramVersion.self, WorkoutDay.self, TemplateExercise.self,
        WorkoutSession.self, SessionExercise.self, SetEntry.self, BodyMeasurement.self,
    ]
}

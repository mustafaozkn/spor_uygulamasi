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
    // MARK: Ekipman profili (v2 – varsayılanlı alanlar, hafif migrasyon)
    /// Harekete özel artış adımı (kg). nil → Ayarlar'daki ekipman varsayılanı
    var incrementOverride: Double? = nil
    /// Kullanılabilir ağırlıklar (kg, artan). Boş → artış adımı kullanılır
    var availableWeights: [Double] = []
    /// Makine koltuk / pim ayarları (ör. "Koltuk 4, sırt 2")
    var seatSettings: String = ""
    /// "total" (toplam) veya "per_dumbbell" (dambıl başına)
    var loadModeRaw: String = LoadMode.total.rawValue
    /// Form / teknik notları (`notes` ekipman notudur)
    var formNotes: String = ""
    /// Kullanıcının eklediği hareket fotoğrafı (JPEG, küçültülmüş). nil → otomatik figür
    @Attribute(.externalStorage) var imageData: Data? = nil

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

    var loadMode: LoadMode {
        get { LoadMode(rawValue: loadModeRaw) ?? .total }
        set { loadModeRaw = newValue.rawValue }
    }

    /// Bu hareket için artış adımı (kg)
    var increment: Double { incrementOverride ?? AppSettings.increment(for: equipment) }

    var weightOptions: WeightOptions { WeightOptions(available: availableWeights, step: increment) }

    /// Antrenman kaydına kopyalanacak ekipman özeti
    var equipmentSnapshot: String {
        var parts: [String] = []
        if !seatSettings.isEmpty { parts.append("Ayar: \(seatSettings)") }
        if loadMode == .perDumbbell { parts.append("Dambıl başına") }
        return parts.joined(separator: " · ")
    }
}

/// Dambıl ağırlığının nasıl girildiği
enum LoadMode: String, CaseIterable, Identifiable {
    /// Toplam ağırlık
    case total
    /// Dambıl başına (hacimde ×2 sayılır)
    case perDumbbell = "per_dumbbell"

    var id: String { rawValue }
    var title: String { self == .total ? "Toplam" : "Dambıl başına" }
    var volumeMultiplier: Double { self == .perDumbbell ? 2 : 1 }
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
    /// "gym" veya "home" (v2). Ev rutinleri aktif programı ve rotasyonu etkilemez.
    var category: String = ProgramCategory.gym.rawValue
    /// Ev rutini türü: core, stretching, mobility (v2)
    var routineType: String = ""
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

    var isHomeRoutine: Bool { category == ProgramCategory.home.rawValue }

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
    // v2
    var trackingRaw: String = TrackingType.reps.rawValue
    var perSide: Bool = false
    var durationMin: Int? = nil
    var durationMax: Int? = nil
    /// Hedef/başlangıç ağırlığı (kg)
    var targetWeight: Double? = nil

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
    var tracking: TrackingType { TrackingType(rawValue: trackingRaw) ?? .reps }

    var targetText: String {
        let core = tracking == .time ? "\(sets) × \(ProgramSchema.durationText(min: durationMin, max: durationMax))" : "\(sets) × \(repsText)"
        return perSide ? core + " (her taraf)" : core
    }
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
    /// "gym" / "home" (v2)
    var category: String = ProgramCategory.gym.rawValue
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

    var isHome: Bool { category == ProgramCategory.home.rawValue }

    /// Süre dağılımı. Yalnızca set başlatıldığında ölçülen süreler dinlenme/set süresi sayılır.
    var timing: TimingBreakdown {
        let sets: [TimedSet] = exercises.flatMap { e in
            e.sets.filter(\.isCompleted).compactMap { s in
                s.completedAt.map { TimedSet(exerciseKey: e.uid.uuidString, startedAt: s.startedAt, completedAt: $0) }
            }
        }
        return SessionTiming.breakdown(sets: sets, sessionStart: startedAt, sessionEnd: endedAt ?? .now)
    }

    /// Ölçülen ortalama dinlenme (yalnızca set başlatma ile ölçülenler)
    var averageRest: TimeInterval? { timing.averageRest }

    /// Plan uyumu: planlanan / tamamlanan çalışma setleri
    var planAdherence: PlanAdherence {
        PlanAdherence.combine(exercises.map { (planned: $0.plannedSetsForAdherence, completed: $0.completedWorkingSets.count) })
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
    // v2
    var trackingRaw: String = TrackingType.reps.rawValue
    var perSide: Bool = false
    var durationMin: Int? = nil
    var durationMax: Int? = nil
    /// Programdaki hedef ağırlık (kg)
    var targetWeight: Double? = nil
    /// Antrenman anındaki yükleme modu (dambıl başına / toplam)
    var loadModeRaw: String = LoadMode.total.rawValue
    /// Antrenman anındaki ekipman ayarı özeti (koltuk vb.)
    var equipmentSnapshot: String = ""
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
    var completedWorkingSets: [SetEntry] { sets.filter { $0.isCompleted && $0.kind == .working && $0.performed.isCountedWorkingSet } }
    var performedSets: [PerformedSet] { sortedSets.map(\.performed) }
    var tracking: TrackingType {
        get { TrackingType(rawValue: trackingRaw) ?? .reps }
        set { trackingRaw = newValue.rawValue }
    }
    var loadMode: LoadMode { LoadMode(rawValue: loadModeRaw) ?? .total }
    var volume: Double {
        guard equipment.countsTowardVolume, tracking == .reps else { return 0 }
        if perSide {
            // Tek taraflı hareket: her iki tarafın tekrarları toplanır
            return completedWorkingSets.reduce(0) { total, s in
                let reps = (s.repsLeft ?? 0) + (s.repsRight ?? 0)
                return total + (s.weight ?? 0) * Double(reps > 0 ? reps : (s.reps ?? 0) * 2)
            } * loadMode.volumeMultiplier
        }
        return Metrics.volume(performedSets, loadMultiplier: loadMode.volumeMultiplier)
    }
    /// Plan karşılaştırmasında kullanılan planlı set sayısı. Programdan gelmeyen (sonradan
    /// eklenen) hareketler plana dahil edilmez.
    var plannedSetsForAdherence: Int { templateEntryId == nil ? 0 : plannedSets }
    var skippedSets: Int { max(0, plannedSetsForAdherence - completedWorkingSets.count) }
    var repsText: String { repsMin == repsMax ? "\(repsMin)" : "\(repsMin)-\(repsMax)" }
    var targetText: String {
        let core = tracking == .time ? "\(plannedSets) × \(ProgramSchema.durationText(min: durationMin, max: durationMax))" : "\(plannedSets) × \(repsText) tekrar"
        return perSide ? core + " (her taraf)" : core
    }
    var exerciseTarget: ExerciseTarget {
        ExerciseTarget(plannedSets: plannedSets, repsMin: repsMin, repsMax: repsMax, targetRIR: targetRIR,
                       tracking: tracking, durationMin: durationMin, durationMax: durationMax)
    }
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
    // v2
    /// Kullanıcı seti başlattığında (isteğe bağlı özellik)
    var startedAt: Date? = nil
    /// Süre bazlı setlerde süre (sn)
    var durationSeconds: Int? = nil
    /// Taraf bazlı tekrarlar
    var repsLeft: Int? = nil
    var repsRight: Int? = nil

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
        PerformedSet(weight: weight, reps: reps, rir: rir, isWarmup: kind == .warmup, isCompleted: isCompleted,
                     durationSeconds: durationSeconds)
    }

    var hasData: Bool { weight != nil || reps != nil || rir != nil || durationSeconds != nil || repsLeft != nil || repsRight != nil }

    /// Ölçülen set süresi (yalnızca set başlatıldıysa)
    var measuredDuration: TimeInterval? {
        guard let s = startedAt, let c = completedAt, c >= s else { return nil }
        return c.timeIntervalSince(s)
    }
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
        UserProfile.self, DailyActivity.self, ManualStepEntry.self, ManualActivity.self,
    ]
}

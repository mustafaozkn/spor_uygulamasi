import Foundation
import SwiftData

// Günlük Aktivite ve Enerji modülünün modelleri.
// Tüm alanlar varsayılanlı/opsiyonel → SwiftData hafif migrasyonu; mevcut tablolara dokunulmaz.

/// Kullanıcı profili (tek kayıt). Enerji hesabının temeli.
@Model
final class UserProfile {
    var age: Int = 30
    var sexRaw: String = Sex.male.rawValue
    var heightCm: Double = 177
    /// Profil kilosu; ölçüm yoksa kullanılır (kg)
    var weightKg: Double = 80
    var waistCm: Double? = nil
    var activityLevelRaw: String = ActivityLevel.sedentary.rawValue
    var occupationRaw: String = Occupation.desk.rawValue
    var goalRaw: String = FitnessGoal.recomp.rawValue
    var trainingDaysText: String = "2-3"
    /// Kullanıcının onayladığı eğilim düzeltmesi (kcal, + daha fazla yemek)
    var calorieAdjustment: Double = 0
    var adjustmentUpdatedAt: Date? = nil
    /// Kullanıcı Apple Health bağlantısını açtı mı (izin iOS tarafından ayrıca yönetilir)
    var healthKitEnabled: Bool = false
    var favoriteKindsRaw: String = "volleyball,walking,core"
    var updatedAt: Date = Date.now

    init(_ d: ProfileData = .initial) {
        apply(d)
    }

    func apply(_ d: ProfileData) {
        age = d.age; sexRaw = d.sex.rawValue; heightCm = d.heightCm; weightKg = d.weightKg; waistCm = d.waistCm
        activityLevelRaw = d.activityLevel.rawValue; occupationRaw = d.occupation.rawValue; goalRaw = d.goal.rawValue
        trainingDaysText = d.trainingDaysText; updatedAt = .now
    }

    var sex: Sex { Sex(rawValue: sexRaw) ?? .male }
    var activityLevel: ActivityLevel { ActivityLevel(rawValue: activityLevelRaw) ?? .sedentary }
    var occupation: Occupation { Occupation(rawValue: occupationRaw) ?? .desk }
    var goal: FitnessGoal { FitnessGoal(rawValue: goalRaw) ?? .recomp }

    var data: ProfileData {
        ProfileData(age: age, sex: sex, heightCm: heightCm, weightKg: weightKg, waistCm: waistCm, activityLevel: activityLevel,
                    occupation: occupation, goal: goal, trainingDaysText: trainingDaysText)
    }

    var favoriteKinds: [ActivityKind] {
        get { favoriteKindsRaw.split(separator: ",").compactMap { ActivityKind(rawValue: String($0)) } }
        set { favoriteKindsRaw = newValue.map(\.rawValue).joined(separator: ",") }
    }
}

/// Apple Health'ten okunan günlük değerlerin önbelleği (yalnızca okuma; yedeğe yazılmaz).
/// nil = veri yok / okunamadı. Sıfır olarak yorumlanmaz.
@Model
final class DailyActivity {
    @Attribute(.unique) var dayKey: String
    var date: Date
    var hkSteps: Double? = nil
    var hkDistanceKm: Double? = nil
    var hkActiveEnergy: Double? = nil
    var hkRestingEnergy: Double? = nil
    var hkSleepHours: Double? = nil
    var hkBodyWeight: Double? = nil
    var hkWorkoutsData: Data? = nil
    /// Saatlik aktif enerji (24 değer, JSON). Zaman aralığı karşılaştırması için; yoksa nil
    var hkActiveHourlyData: Data? = nil
    var lastSyncedAt: Date? = nil

    init(dayKey: String, date: Date) {
        self.dayKey = dayKey
        self.date = date
    }

    var hkWorkouts: [HKWorkoutInfo] {
        get {
            guard let d = hkWorkoutsData else { return [] }
            return (try? BackupFile.decoder().decode([HKWorkoutInfo].self, from: d)) ?? []
        }
        set { hkWorkoutsData = try? BackupFile.encoder().encode(newValue) }
    }

    var hkActiveHourly: [Double]? {
        get { hkActiveHourlyData.flatMap { try? JSONDecoder().decode([Double].self, from: $0) } }
        set { hkActiveHourlyData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    /// Veri gün bittikten sonra mı okundu? (false → değerler günün yalnızca bir kısmını kapsar)
    var isCompleteForDay: Bool {
        guard let s = lastSyncedAt else { return false }
        return s >= ActivityDay.end(date)
    }

    var hasAnyHealthData: Bool {
        hkSteps != nil || hkActiveEnergy != nil || hkRestingEnergy != nil || !hkWorkouts.isEmpty
    }
}

enum ManualStepSource: String, CaseIterable {
    case quick, custom, duration
    var title: String {
        switch self {
        case .quick: return "Hızlı ekleme"
        case .custom: return "Özel miktar"
        case .duration: return "Yürüme süresinden"
        }
    }
}

/// Telefonun kaydetmediği hareket için kullanıcı tahmini adım kaydı. Apple Health'e yazılmaz.
@Model
final class ManualStepEntry {
    @Attribute(.unique) var uid: UUID
    var date: Date
    var steps: Int
    var sourceRaw: String = ManualStepSource.quick.rawValue
    var minutes: Int? = nil
    var note: String = ""
    var createdAt: Date = Date.now
    /// Kullanıcının seçtiği sınıf: günlük hareketlilik (varsayılan) veya spor aktivitesi
    var categoryRaw: String = ManualStepCategory.movement.rawValue
    /// Başlangıç saati (isteğe bağlı) – Apple Health ve aktivitelerle zaman çakışması kontrolü
    var startTime: Date? = nil

    init(uid: UUID = UUID(), date: Date, steps: Int, source: ManualStepSource = .quick, minutes: Int? = nil, note: String = "",
         category: ManualStepCategory = .movement, startTime: Date? = nil) {
        self.uid = uid; self.date = date; self.steps = steps; self.sourceRaw = source.rawValue; self.minutes = minutes; self.note = note
        self.categoryRaw = category.rawValue; self.startTime = startTime
    }

    var source: ManualStepSource { ManualStepSource(rawValue: sourceRaw) ?? .custom }
    var category: ManualStepCategory {
        get { ManualStepCategory(rawValue: categoryRaw) ?? .movement }
        set { categoryRaw = newValue.rawValue }
    }

    var input: ManualStepInput {
        ManualStepInput(id: uid.uuidString, steps: Double(steps), category: category, start: startTime, minutes: minutes)
    }
}

enum ActivityRecordSource: String {
    case manual, workout
}

/// Manuel girilen spor/aktivite veya bitirilen SporTakip antrenmanından üretilen kayıt.
@Model
final class ManualActivity {
    @Attribute(.unique) var uid: UUID
    /// Aktivitenin günü (saat bilinmiyorsa günün herhangi bir anı)
    var date: Date
    var startTime: Date? = nil
    var minutes: Int
    var kindRaw: String
    var intensityRaw: String = Intensity.moderate.rawValue
    /// Kullanıcının elle düzelttiği net kcal
    var kcalOverride: Double? = nil
    /// Telefon/saat üzerindeydi → Apple Health verisinde zaten olabilir
    var deviceWorn: Bool = false
    /// Planlanan (henüz yapılmadı)
    var isPlanned: Bool = false
    var note: String = ""
    var sourceRaw: String = ActivityRecordSource.manual.rawValue
    /// Kaynak SporTakip antrenmanı
    var sessionUID: UUID? = nil
    /// Uygulamanın kayıt anındaki tahmini (kuvvet antrenmanı için süre/set/dinlenme tabanlı)
    var estimatedKcal: Double? = nil
    var estimateNote: String = ""
    var createdAt: Date = Date.now

    init(uid: UUID = UUID(), date: Date, startTime: Date? = nil, minutes: Int, kind: ActivityKind, intensity: Intensity = .moderate,
         deviceWorn: Bool = false, isPlanned: Bool = false, note: String = "") {
        self.uid = uid; self.date = date; self.startTime = startTime; self.minutes = minutes; self.kindRaw = kind.rawValue
        self.intensityRaw = intensity.rawValue; self.deviceWorn = deviceWorn; self.isPlanned = isPlanned; self.note = note
    }

    var kind: ActivityKind {
        get { ActivityKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }
    var intensity: Intensity {
        get { Intensity(rawValue: intensityRaw) ?? .moderate }
        set { intensityRaw = newValue.rawValue }
    }
    var source: ActivityRecordSource { ActivityRecordSource(rawValue: sourceRaw) ?? .manual }
    var isFromWorkout: Bool { source == .workout }

    var input: ActivityInput {
        ActivityInput(id: uid.uuidString, kind: kind, intensity: intensity, minutes: minutes, start: startTime,
                      kcalOverride: kcalOverride, precomputedKcal: estimatedKcal, deviceWorn: deviceWorn,
                      isPlanned: isPlanned, title: isFromWorkout && !note.isEmpty ? note : kind.title)
    }
}

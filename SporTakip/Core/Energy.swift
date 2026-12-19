import Foundation

// MARK: - Profil tipleri

public enum Sex: String, Codable, CaseIterable, Identifiable {
    case male, female
    public var id: String { rawValue }
    public var title: String { self == .male ? "Erkek" : "Kadın" }
}

/// Egzersiz HARİÇ günlük yaşam hareketliliği.
public enum ActivityLevel: String, Codable, CaseIterable, Identifiable {
    case sedentary, light, moderate, active
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .sedentary: return "Az hareketli"
        case .light: return "Hafif hareketli"
        case .moderate: return "Orta hareketli"
        case .active: return "Çok hareketli"
        }
    }
    /// BMR çarpanı (egzersiz hariç). Egzersiz ayrıca eklenir → aynı enerji iki kez sayılmaz.
    public var lifestyleFactor: Double {
        switch self {
        case .sedentary: return 1.10
        case .light: return 1.25
        case .moderate: return 1.40
        case .active: return 1.55
        }
    }
    /// Adım verisi yokken beklenen tipik günlük adım (yalnızca öngörüde kullanılır).
    public var typicalSteps: Int {
        switch self {
        case .sedentary: return 4000
        case .light: return 6500
        case .moderate: return 9000
        case .active: return 12000
        }
    }
}

public enum Occupation: String, Codable, CaseIterable, Identifiable {
    case desk, active
    public var id: String { rawValue }
    public var title: String { self == .desk ? "Masa başı" : "Hareketli" }
    /// Adımlar dışındaki gündelik yaşam payı (BMR oranı): ayakta durma, ev işleri vb.
    public var livingFactor: Double { self == .desk ? 0.10 : 0.20 }
}

public enum FitnessGoal: String, Codable, CaseIterable, Identifiable {
    case fatLoss, recomp, maintain, gain
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .fatLoss: return "Yağ kaybı"
        case .recomp: return "Yağ azaltırken kas kazanımı"
        case .maintain: return "Kilo koruma"
        case .gain: return "Kas kazanımı"
        }
    }
    /// Haftalık kilo değişimi hedef aralığı (% vücut ağırlığı / hafta)
    public var weeklyRatePct: ClosedRange<Double> {
        switch self {
        case .fatLoss: return -1.0 ... -0.25
        case .recomp: return -0.5 ... 0.1
        case .maintain: return -0.25 ... 0.25
        case .gain: return 0.1 ... 0.5
        }
    }
}

public enum Intensity: String, Codable, CaseIterable, Identifiable {
    case light, moderate, high
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .light: return "Hafif"
        case .moderate: return "Orta"
        case .high: return "Yüksek"
        }
    }
}

public enum ActivityKind: String, Codable, CaseIterable, Identifiable {
    case volleyball, football, basketball, walking, running, cycling, swimming, tennis, core, stretching, strength, other
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .volleyball: return "Voleybol"
        case .football: return "Halı saha futbolu"
        case .basketball: return "Basketbol"
        case .walking: return "Yürüyüş"
        case .running: return "Koşu"
        case .cycling: return "Bisiklet"
        case .swimming: return "Yüzme"
        case .tennis: return "Tenis"
        case .core: return "Evde core"
        case .stretching: return "Esneme / hareketlilik"
        case .strength: return "Ağırlık antrenmanı"
        case .other: return "Diğer"
        }
    }

    public var systemImage: String {
        switch self {
        case .volleyball: return "volleyball.fill"
        case .football: return "soccerball"
        case .basketball: return "basketball.fill"
        case .walking: return "figure.walk"
        case .running: return "figure.run"
        case .cycling: return "bicycle"
        case .swimming: return "figure.pool.swim"
        case .tennis: return "tennisball.fill"
        case .core: return "figure.core.training"
        case .stretching: return "figure.flexibility"
        case .strength: return "dumbbell.fill"
        case .other: return "figure.mixed.cardio"
        }
    }

    /// Brüt MET (Compendium of Physical Activities yaklaşık değerleri)
    public func met(_ i: Intensity) -> Double {
        let t: (Double, Double, Double)
        switch self {
        case .volleyball: t = (3.0, 4.0, 6.0)
        case .football: t = (5.0, 7.0, 10.0)
        case .basketball: t = (4.5, 6.5, 8.0)
        case .walking: t = (2.8, 3.5, 5.0)
        case .running: t = (7.0, 9.0, 11.5)
        case .cycling: t = (4.0, 6.8, 9.0)
        case .swimming: t = (5.0, 7.0, 9.8)
        case .tennis: t = (5.0, 7.0, 8.0)
        case .core: t = (2.8, 3.8, 5.0)
        case .stretching: t = (2.3, 2.5, 3.0)
        case .strength: t = (3.5, 4.5, 5.5)
        case .other: t = (3.0, 4.5, 6.5)
        }
        switch i {
        case .light: return t.0
        case .moderate: return t.1
        case .high: return t.2
        }
    }

    /// Aktivite sırasında atılan yaklaşık adım/dk. Telefon/saat kaydettiyse Health adımlarında,
    /// manuel adım olarak girildiyse manuel adımlarda bulunabilir → mükerrer sayım kontrolünde kullanılır.
    public func impliedStepsPerMinute(_ i: Intensity) -> Double {
        switch self {
        case .volleyball: return 25
        case .football: return 70
        case .basketball: return 60
        case .tennis: return 50
        case .walking: return Double(EnergyMath.walkingCadence(i))
        case .running: return 160
        default: return 0
        }
    }

    public var quickDurations: [Int] {
        switch self {
        case .volleyball, .football, .basketball, .tennis: return [30, 60, 90, 120]
        case .walking: return [15, 30, 45, 60]
        case .running, .cycling, .swimming: return [20, 30, 45, 60]
        case .core, .stretching: return [10, 15, 20, 30]
        case .strength: return [45, 60, 75, 90]
        case .other: return [15, 30, 45, 60]
        }
    }
}

public struct ProfileData: Codable, Equatable {
    public var age: Int
    public var sex: Sex
    public var heightCm: Double
    public var weightKg: Double
    public var waistCm: Double?
    public var activityLevel: ActivityLevel
    public var occupation: Occupation
    public var goal: FitnessGoal
    public var trainingDaysText: String

    public init(age: Int, sex: Sex, heightCm: Double, weightKg: Double, waistCm: Double?,
                activityLevel: ActivityLevel, occupation: Occupation, goal: FitnessGoal, trainingDaysText: String) {
        self.age = age; self.sex = sex; self.heightCm = heightCm; self.weightKg = weightKg; self.waistCm = waistCm
        self.activityLevel = activityLevel; self.occupation = occupation; self.goal = goal; self.trainingDaysText = trainingDaysText
    }

    /// Kullanıcının verdiği başlangıç profili
    public static let initial = ProfileData(age: 30, sex: .male, heightCm: 177, weightKg: 80, waistCm: 93,
                                            activityLevel: .sedentary, occupation: .desk, goal: .recomp,
                                            trainingDaysText: "2-3")
}

// MARK: - Temel formüller

public enum EnergyMath {
    /// Mifflin-St Jeor
    public static func bmr(weightKg: Double, heightCm: Double, age: Int, sex: Sex) -> Double {
        10 * weightKg + 6.25 * heightCm - 5 * Double(age) + (sex == .male ? 5 : -161)
    }

    /// Net (BMR üzerine eklenen) aktivite enerjisi. Brüt MET BMR'nin üstüne eklenmez.
    public static func netKcal(met: Double, weightKg: Double, minutes: Double) -> Double {
        max(0, met - 1) * weightKg * minutes / 60
    }

    public static func strideMeters(heightCm: Double) -> Double { heightCm * 0.415 / 100 }

    /// Yürüyüşün net enerjisi ≈ 0,5 kcal/kg/km
    public static func stepNetKcal(steps: Double, heightCm: Double, weightKg: Double) -> Double {
        guard steps > 0 else { return 0 }
        return steps * strideMeters(heightCm: heightCm) / 1000 * 0.5 * weightKg
    }

    public static func walkingCadence(_ i: Intensity) -> Int {
        switch i {
        case .light: return 90
        case .moderate: return 105
        case .high: return 120
        }
    }

    /// Yürüme süresinden adım tahmini
    public static func stepsFromWalking(minutes: Int, intensity: Intensity) -> Int {
        max(0, minutes) * walkingCadence(intensity)
    }

    public static func round10(_ v: Double) -> Int { Int((v / 10).rounded()) * 10 }
}

// MARK: - Kuvvet antrenmanı tahmini

public struct StrengthWorkoutInput: Equatable {
    public var totalSeconds: Double
    public var setSeconds: Double
    public var measuredSetCount: Int
    public var restSeconds: Double
    public var pauseSeconds: Double
    public var completedSets: Int
    public var averageRIR: Double?

    public init(totalSeconds: Double, setSeconds: Double = 0, measuredSetCount: Int = 0, restSeconds: Double = 0,
                pauseSeconds: Double = 0, completedSets: Int, averageRIR: Double? = nil) {
        self.totalSeconds = totalSeconds; self.setSeconds = setSeconds; self.measuredSetCount = measuredSetCount
        self.restSeconds = restSeconds; self.pauseSeconds = pauseSeconds; self.completedSets = completedSets
        self.averageRIR = averageRIR
    }
}

public struct StrengthEstimate: Equatable {
    public var netKcal: Double
    public var minutes: Int
    public var intensity: Intensity
    public var usedMeasuredTiming: Bool
    public var note: String
}

public enum StrengthEstimator {
    public static let maxCountedMinutes: Double = 180

    public static func intensity(for input: StrengthWorkoutInput) -> Intensity {
        if let rir = input.averageRIR {
            if rir <= 1.5 { return .high }
            if rir <= 3 { return .moderate }
            return .light
        }
        let hours = max(input.totalSeconds - input.pauseSeconds, 60) / 3600
        let density = Double(input.completedSets) / hours
        if density >= 24 { return .high }
        if density >= 14 { return .moderate }
        return .light
    }

    /// Kaldırılan hacim (kg × tekrar) KULLANILMAZ: enerji süre, set/dinlenme dağılımı ve yoğunluktan gelir.
    public static func estimate(_ input: StrengthWorkoutInput, weightKg: Double) -> StrengthEstimate {
        let i = intensity(for: input)
        let active = min(max(0, input.totalSeconds - input.pauseSeconds), maxCountedMinutes * 60)
        let minutes = Int((active / 60).rounded())
        if input.measuredSetCount >= 3, input.setSeconds > 0 {
            let setMET: Double = i == .high ? 9 : (i == .moderate ? 7.5 : 6)
            let set = min(input.setSeconds, active)
            let rest = min(input.restSeconds, active - set)
            let other = max(0, active - set - rest)
            let kcal = EnergyMath.netKcal(met: setMET, weightKg: weightKg, minutes: set / 60)
                + EnergyMath.netKcal(met: 2.5, weightKg: weightKg, minutes: rest / 60)
                + EnergyMath.netKcal(met: 2.5, weightKg: weightKg, minutes: other / 60)
            return StrengthEstimate(netKcal: kcal, minutes: minutes, intensity: i, usedMeasuredTiming: true,
                                    note: "Ölçülen set (\(Int(set / 60)) dk) ve dinlenme (\(Int(rest / 60)) dk) süreleri, vücut ağırlığı ve \(i.title.lowercased()) yoğunluk ile tahmin edildi.")
        }
        let kcal = EnergyMath.netKcal(met: ActivityKind.strength.met(i), weightKg: weightKg, minutes: active / 60)
        return StrengthEstimate(netKcal: kcal, minutes: minutes, intensity: i, usedMeasuredTiming: false,
                                note: "Toplam süre (\(minutes) dk), vücut ağırlığı ve \(i.title.lowercased()) yoğunluk ile tahmin edildi (set süresi ölçülmedi).")
    }
}

// MARK: - Apple Health antrenmanları ve eşleştirme

public struct HKWorkoutInfo: Codable, Equatable, Identifiable {
    public var id: String
    public var kind: ActivityKind?
    public var name: String
    public var start: Date
    public var end: Date
    /// Aktif enerji (kcal). Bilinmiyorsa nil — sıfır değildir.
    public var activeKcal: Double?
    public var source: String?

    public init(id: String, kind: ActivityKind?, name: String, start: Date, end: Date, activeKcal: Double?, source: String? = nil) {
        self.id = id; self.kind = kind; self.name = name; self.start = start; self.end = end; self.activeKcal = activeKcal; self.source = source
    }
    public var minutes: Double { end.timeIntervalSince(start) / 60 }
}

/// Hesaplamaya giren bir aktivite (manuel girilmiş ya da SporTakip antrenmanından üretilmiş).
public struct ActivityInput: Equatable, Identifiable {
    public var id: String
    public var kind: ActivityKind
    public var intensity: Intensity
    public var minutes: Int
    public var start: Date?
    /// Kullanıcının elle düzelttiği kcal (net)
    public var kcalOverride: Double?
    /// Uygulamanın hesapladığı tahmin (örn. kuvvet antrenmanı). nil ise MET ile hesaplanır.
    public var precomputedKcal: Double?
    /// Aktivite sırasında telefon/saat üzerindeydi → Health verisinde zaten var olabilir
    public var deviceWorn: Bool
    /// Planlanan, henüz yapılmadı
    public var isPlanned: Bool
    public var title: String

    public init(id: String, kind: ActivityKind, intensity: Intensity = .moderate, minutes: Int, start: Date? = nil,
                kcalOverride: Double? = nil, precomputedKcal: Double? = nil, deviceWorn: Bool = false,
                isPlanned: Bool = false, title: String? = nil) {
        self.id = id; self.kind = kind; self.intensity = intensity; self.minutes = minutes; self.start = start
        self.kcalOverride = kcalOverride; self.precomputedKcal = precomputedKcal; self.deviceWorn = deviceWorn
        self.isPlanned = isPlanned; self.title = title ?? kind.title
    }

    public var end: Date? { start.map { $0.addingTimeInterval(Double(minutes) * 60) } }
    public var impliedSteps: Double { kind.impliedStepsPerMinute(intensity) * Double(minutes) }

    public func estimatedNetKcal(weightKg: Double) -> Double {
        if let o = kcalOverride { return max(0, o) }
        if let p = precomputedKcal { return max(0, p) }
        return EnergyMath.netKcal(met: kind.met(intensity), weightKg: weightKg, minutes: Double(minutes))
    }
}

public enum ActivityMatcher {
    /// Manuel aktivite → eşleşen Health antrenmanı. Her Health antrenmanı en fazla bir kez eşleşir.
    public static func match(_ activities: [ActivityInput], _ workouts: [HKWorkoutInfo]) -> [String: String] {
        var used = Set<String>()
        var result: [String: String] = [:]
        // Önce saati bilinenler (daha güvenilir), sonra saatsizler
        let ordered = activities.filter { !$0.isPlanned }.sorted { ($0.start != nil ? 0 : 1) < ($1.start != nil ? 0 : 1) }
        for a in ordered {
            var best: (id: String, score: Double)?
            for w in workouts where !used.contains(w.id) {
                let s = score(a, w)
                if s > 0, s > (best?.score ?? 0) { best = (w.id, s) }
            }
            if let b = best { used.insert(b.id); result[a.id] = b.id }
        }
        return result
    }

    static func score(_ a: ActivityInput, _ w: HKWorkoutInfo) -> Double {
        if let s = a.start, let e = a.end {
            let overlap = min(e, w.end).timeIntervalSince(max(s, w.start))
            guard overlap > 0 else { return 0 }
            let shorter = min(e.timeIntervalSince(s), w.end.timeIntervalSince(w.start))
            guard shorter > 0, overlap >= 0.5 * shorter else { return 0 }
            return 1 + overlap / max(shorter, 1)
        }
        // Saat yok: aynı tür ve benzer süre (gün aynı olduğu için çağıran filtreler)
        guard w.kind == a.kind, a.minutes > 0 else { return 0 }
        let ratio = w.minutes / Double(a.minutes)
        guard ratio >= 0.5, ratio <= 2 else { return 0 }
        return 1 - abs(1 - ratio) / 2
    }
}

// MARK: - Günlük enerji

public enum EnergySource: String, Codable {
    case measured, estimated
    public var title: String { self == .measured ? "ölçülen" : "tahmini" }
}

public enum EnergyMethod: String, Codable {
    /// Apple Health dinlenme/aktif enerjisi
    case health
    /// BMR + adım sayısı + aktiviteler
    case steps
    /// BMR + profil aktivite seviyesi + aktiviteler
    case profile

    public var title: String {
        switch self {
        case .health: return "Apple Health aktif enerjisi"
        case .steps: return "BMR + adımlar + aktiviteler"
        case .profile: return "BMR + profil aktivite seviyesi + aktiviteler"
        }
    }
}

public enum DayPhase: Equatable {
    case complete
    case inProgress(elapsedFraction: Double)
    case future
}

public struct DayEnergyInput {
    public var profile: ProfileData
    /// O gün için kullanılacak vücut ağırlığı (ölçüm → Health → profil)
    public var weightKg: Double
    public var phase: DayPhase
    public var hkSteps: Double?
    public var hkActiveKcal: Double?
    public var hkRestingKcal: Double?
    public var hkWorkouts: [HKWorkoutInfo]
    public var manualSteps: Double
    public var activities: [ActivityInput]
    /// Son tam günlerin Health dinlenme enerjisi ortalaması (makul aralıktakiler)
    public var restingReference: Double?
    /// Son tam günlerin günlük hareket enerjisi ortalaması (egzersiz hariç); bugün öngörüsü için
    public var typicalMovement: Double?

    public init(profile: ProfileData, weightKg: Double? = nil, phase: DayPhase, hkSteps: Double? = nil, hkActiveKcal: Double? = nil,
                hkRestingKcal: Double? = nil, hkWorkouts: [HKWorkoutInfo] = [], manualSteps: Double = 0,
                activities: [ActivityInput] = [], restingReference: Double? = nil, typicalMovement: Double? = nil) {
        self.profile = profile; self.weightKg = weightKg ?? profile.weightKg; self.phase = phase; self.hkSteps = hkSteps
        self.hkActiveKcal = hkActiveKcal; self.hkRestingKcal = hkRestingKcal; self.hkWorkouts = hkWorkouts
        self.manualSteps = manualSteps; self.activities = activities; self.restingReference = restingReference
        self.typicalMovement = typicalMovement
    }
}

public struct EnergyComponent: Equatable, Identifiable {
    public enum Status: String, Equatable {
        case counted, planned, includedInHealth, excluded
    }
    public var id: String
    public var label: String
    public var kcal: Double
    public var source: EnergySource
    public var status: Status
    public var detail: String?
    public var kind: ActivityKind?
    public var minutes: Int?

    public var isCounted: Bool { status == .counted || status == .planned }
}

public struct DayEnergyResult: Equatable {
    public var method: EnergyMethod
    public var phase: DayPhase
    public var bmr: Double
    public var ree: EnergyComponent
    /// Egzersiz dışı günlük hareket (gerçekleşen / şimdiye kadar)
    public var movement: EnergyComponent
    /// Gün sonu için öngörülen hareket (tam günlerde movement ile aynı)
    public var projectedMovement: Double
    public var activities: [EnergyComponent]
    public var tef: Double
    /// Tam gün (veya gün sonu öngörüsü) toplam enerji harcaması
    public var tdee: Double
    /// Şimdiye kadar gerçekleşen aktif enerji (hareket + yapılan sporlar)
    public var activeSoFar: Double
    public var totalSteps: Double?
    public var countedManualSteps: Double
    public var notes: [String]

    public var exerciseKcal: Double { activities.filter(\.isCounted).reduce(0) { $0 + $1.kcal } }
    /// Ölçülmemiş (tahmini) spor enerjisi: güvenlik payı bundan hesaplanır
    public var estimatedExerciseKcal: Double {
        activities.filter { $0.isCounted && $0.source == .estimated }.reduce(0) { $0 + $1.kcal }
    }
    public var isProjection: Bool { phase != .complete }
}

public enum EnergyCalculator {
    public static let tefRatio = 0.10

    public static func day(_ input: DayEnergyInput) -> DayEnergyResult {
        let p = input.profile
        let kg = input.weightKg
        let bmr = EnergyMath.bmr(weightKg: kg, heightCm: p.heightCm, age: p.age, sex: p.sex)
        var notes: [String] = []
        let isComplete = input.phase == .complete

        // --- Health antrenmanı eşleştirmesi
        let done = input.activities.filter { !$0.isPlanned }
        let matches = ActivityMatcher.match(done, input.hkWorkouts)

        // --- Yöntem seçimi (eksik veri sıfır sayılmaz)
        let stepEnergyHK = input.hkSteps.map { EnergyMath.stepNetKcal(steps: $0, heightCm: p.heightCm, weightKg: kg) }
        let method: EnergyMethod
        if let active = input.hkActiveKcal, active > 0, active >= 0.5 * (stepEnergyHK ?? 0) {
            method = .health
        } else if input.hkSteps != nil {
            method = .steps
            if input.hkActiveKcal != nil {
                notes.append("Apple Health aktif enerjisi adım sayısına göre düşük/eksik görünüyor; adımlardan tahmin edildi.")
            }
        } else {
            method = .profile
            notes.append("Apple Health adım/enerji verisi yok (sıfır kabul edilmedi); günlük hareket profil seviyesinden tahmin edildi.")
        }

        // --- Dinlenme enerjisi
        var ree = EnergyComponent(id: "ree", label: "Bazal metabolizma (BMR)", kcal: bmr, source: .estimated, status: .counted,
                                  detail: "Mifflin-St Jeor, \(fmt(kg)) kg")
        if isComplete, let r = input.hkRestingKcal, r >= 0.8 * bmr, r <= 1.25 * bmr {
            ree = EnergyComponent(id: "ree", label: "Dinlenme enerjisi (Apple Health)", kcal: r, source: .measured, status: .counted,
                                  detail: "BMR tahmini: \(Int(bmr)) kcal")
        } else if !isComplete, let r = input.restingReference, r >= 0.8 * bmr, r <= 1.25 * bmr {
            ree = EnergyComponent(id: "ree", label: "Dinlenme enerjisi (Health ortalaması)", kcal: r, source: .measured, status: .counted,
                                  detail: "Son günlerin Apple Health ortalaması; BMR: \(Int(bmr)) kcal")
        } else if isComplete, let r = input.hkRestingKcal {
            notes.append("Apple Health dinlenme enerjisi (\(Int(r)) kcal) BMR'ye göre makul aralık dışında; BMR kullanıldı.")
        }

        // --- Aktiviteler
        var comps: [EnergyComponent] = []
        var hkWorkoutKcal = 0.0
        var wornImpliedSteps = 0.0       // Health adımlarında bulunan spor adımları
        var unwornImpliedSteps = 0.0     // manuel adım olarak girilmiş olabilecek spor adımları
        var exerciseMinutes = 0.0

        for w in input.hkWorkouts {
            exerciseMinutes += w.minutes
            wornImpliedSteps += (w.kind?.impliedStepsPerMinute(.moderate) ?? 0) * w.minutes
            if let k = w.activeKcal {
                hkWorkoutKcal += k
                // Health yönteminde bu enerji aktif enerjiden ayrılır (hareket = aktif − antrenmanlar), burada bir kez sayılır
                comps.append(EnergyComponent(id: "hk-\(w.id)", label: w.name, kcal: k, source: .measured, status: .counted,
                                             detail: method == .health ? "Apple Health antrenmanı (aktif enerjiden ayrıldı)" : "Apple Health antrenmanı",
                                             kind: w.kind, minutes: Int(w.minutes.rounded())))
            } else {
                let est = EnergyMath.netKcal(met: (w.kind ?? .other).met(.moderate), weightKg: kg, minutes: w.minutes)
                comps.append(EnergyComponent(id: "hk-\(w.id)", label: w.name, kcal: est, source: .estimated,
                                             status: method == .health ? .includedInHealth : .counted,
                                             detail: method == .health ? "Apple Health aktif enerjisine dahil" : "Enerji kaydı yok; süreden tahmin",
                                             kind: w.kind, minutes: Int(w.minutes.rounded())))
            }
        }

        for a in done {
            let kcal = a.estimatedNetKcal(weightKg: kg)
            if let wid = matches[a.id] {
                let name = input.hkWorkouts.first { $0.id == wid }?.name ?? "Apple Health"
                comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: .estimated, status: .excluded,
                                             detail: "Apple Health'le eşleşti (\(name)) – tekrar sayılmadı", kind: a.kind, minutes: a.minutes))
                continue
            }
            exerciseMinutes += Double(a.minutes)
            if a.deviceWorn, method != .profile {
                wornImpliedSteps += a.impliedSteps
                if method == .health {
                    comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: .estimated, status: .includedInHealth,
                                                 detail: "Cihaz üzerindeydi – Apple Health aktif enerjisine dahil", kind: a.kind, minutes: a.minutes))
                    continue
                }
            } else {
                unwornImpliedSteps += a.impliedSteps
            }
            let src: EnergySource = .estimated
            let detail = a.kcalOverride != nil ? "Elle düzeltilmiş tahmin" : "Net MET tahmini (\(a.intensity.title.lowercased()))"
            comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: src, status: .counted,
                                         detail: detail, kind: a.kind, minutes: a.minutes))
        }

        // Planlananlar: yalnızca tamamlanmamış günlerde ve aynı tür gerçekleşmediyse
        let doneKinds = Set(done.map(\.kind)).union(input.hkWorkouts.compactMap(\.kind))
        var plannedKcal = 0.0
        for a in input.activities where a.isPlanned {
            let kcal = a.estimatedNetKcal(weightKg: kg)
            if isComplete {
                comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: .estimated, status: .excluded,
                                             detail: "Planlanmıştı, yapılmadı olarak sayıldı", kind: a.kind, minutes: a.minutes))
            } else if doneKinds.contains(a.kind) {
                comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: .estimated, status: .excluded,
                                             detail: "Aynı türde aktivite gerçekleşti – plan tekrar sayılmadı", kind: a.kind, minutes: a.minutes))
            } else {
                plannedKcal += kcal
                exerciseMinutes += Double(a.minutes)
                comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: .estimated, status: .planned,
                                             detail: "Planlanan – gün sonu öngörüsüne eklendi", kind: a.kind, minutes: a.minutes))
            }
        }

        // --- Manuel adımlar: telefonsuz spor adımları düşülür
        let countedManual = max(0, input.manualSteps - unwornImpliedSteps)
        if input.manualSteps > 0, countedManual < input.manualSteps {
            notes.append("Manuel adımlardan \(Int(input.manualSteps - countedManual)) adım, aynı gün girilen sporun içinde sayıldığı için düşüldü.")
        }
        let manualEnergy = EnergyMath.stepNetKcal(steps: countedManual, heightCm: p.heightCm, weightKg: kg)

        // --- Günlük hareket (egzersiz hariç)
        let livingBase = bmr * p.occupation.livingFactor * max(0, 1 - exerciseMinutes / (16 * 60))
        var movementKcal: Double
        var movementSource: EnergySource = .estimated
        var movementDetail: String
        var totalSteps: Double? = input.hkSteps.map { $0 + countedManual }
        var expectedMovement: Double

        switch method {
        case .health:
            let hkMove = max(0, (input.hkActiveKcal ?? 0) - hkWorkoutKcal)
            movementKcal = hkMove + manualEnergy
            movementSource = manualEnergy > 0 ? .estimated : .measured
            movementDetail = "Apple Health aktif enerjisi \(Int(input.hkActiveKcal ?? 0)) kcal"
                + (hkWorkoutKcal > 0 ? " − Health antrenmanları \(Int(hkWorkoutKcal))" : "")
                + (manualEnergy > 0 ? " + manuel adımlar \(Int(manualEnergy)) (tahmini)" : "")
            expectedMovement = input.typicalMovement
                ?? (bmr * (p.activityLevel.lifestyleFactor - 1))
        case .steps:
            let hkStepsNet = max(0, (input.hkSteps ?? 0) - wornImpliedSteps)
            let stepsEnergy = EnergyMath.stepNetKcal(steps: hkStepsNet + countedManual, heightCm: p.heightCm, weightKg: kg)
            movementKcal = livingBase + stepsEnergy
            movementDetail = "Günlük yaşam payı \(Int(livingBase)) + \(Int(hkStepsNet + countedManual)) adım \(Int(stepsEnergy)) kcal"
                + (wornImpliedSteps > 0 ? " (spor sırasındaki \(Int(min(wornImpliedSteps, input.hkSteps ?? 0))) adım sporun içinde sayıldı)" : "")
            expectedMovement = input.typicalMovement
                ?? (livingBase + EnergyMath.stepNetKcal(steps: Double(p.activityLevel.typicalSteps), heightCm: p.heightCm, weightKg: kg))
        case .profile:
            let lifestyle = bmr * (p.activityLevel.lifestyleFactor - 1)
            let fromManual = livingBase + manualEnergy
            if countedManual > 0, fromManual > lifestyle {
                movementKcal = fromManual
                movementDetail = "Günlük yaşam payı \(Int(livingBase)) + manuel \(Int(countedManual)) adım \(Int(manualEnergy)) kcal"
            } else {
                movementKcal = lifestyle
                movementDetail = "Profil: \(p.activityLevel.title) (BMR × \(String(format: "%.2f", p.activityLevel.lifestyleFactor)), egzersiz hariç)"
                if countedManual > 0 {
                    notes.append("Manuel adımlar profil seviyesinin içinde kaldı; ayrıca eklenmedi.")
                }
            }
            totalSteps = countedManual > 0 ? countedManual : nil
            expectedMovement = input.typicalMovement ?? lifestyle
            if !isComplete { expectedMovement = max(expectedMovement, lifestyle) }
        }

        // --- Gün sonu öngörüsü
        var projectedMovement = movementKcal
        if !isComplete, method != .profile {
            projectedMovement = max(movementKcal, expectedMovement)
            if projectedMovement > movementKcal {
                notes.append(input.typicalMovement != nil
                             ? "Gün bitmedi: günlük hareket son günlerin ortalamasıyla (\(Int(expectedMovement)) kcal) öngörüldü."
                             : "Gün bitmedi: günlük hareket profil seviyesine göre öngörüldü.")
            }
        }

        let movement = EnergyComponent(id: "movement", label: "Günlük hareket", kcal: movementKcal, source: movementSource,
                                       status: .counted, detail: movementDetail)
        let countedExercise = comps.filter(\.isCounted).reduce(0) { $0 + $1.kcal }
        let base = ree.kcal + projectedMovement + countedExercise
        let tef = base * tefRatio
        let tdee = base + tef
        let activeSoFar = movementKcal + (countedExercise - plannedKcal)

        if !matches.isEmpty {
            notes.append("\(matches.count) manuel aktivite Apple Health antrenmanıyla eşleşti ve tekrar sayılmadı.")
        }
        notes.append("Tüm enerji değerleri tahminidir.")

        return DayEnergyResult(method: method, phase: input.phase, bmr: bmr, ree: ree, movement: movement,
                               projectedMovement: projectedMovement, activities: comps, tef: tef, tdee: tdee,
                               activeSoFar: activeSoFar, totalSteps: totalSteps, countedManualSteps: countedManual, notes: notes)
    }

    static func fmt(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }
}

// MARK: - Kalori hedefi

public struct CalorieTarget: Equatable {
    public var tdee: Double
    public var goal: FitnessGoal
    /// Hedefe göre açık (pozitif = açık, negatif = fazla)
    public var goalDeficit: Double
    /// Tahmini spor kalorilerine karşı güvenlik payı
    public var estimateBuffer: Double
    /// Kullanıcının onayladığı eğilim düzeltmesi (+ daha fazla yemek)
    public var adjustment: Double
    public var recommended: Int
    public var floor: Double
    public var floorApplied: Bool
    public var capApplied: Bool

    /// TDEE − önerilen (toplam açık; negatifse fazla)
    public var totalDeficit: Int { EnergyMath.round10(tdee) - recommended }
    public var maintenance: Int { EnergyMath.round10(tdee) }
}

public enum CalorieTargets {
    public static let maxDeficitRatio = 0.25

    public static func goalDeficit(goal: FitnessGoal, tdee: Double) -> Double {
        switch goal {
        case .fatLoss: return min(500, 0.20 * tdee)
        case .recomp: return min(300, 0.10 * tdee)
        case .maintain: return 0
        case .gain: return -min(300, 0.10 * tdee)
        }
    }

    public static func floor(bmr: Double, sex: Sex) -> Double { max(bmr, sex == .male ? 1500 : 1200) }

    public static func target(tdee: Double, bmr: Double, sex: Sex, goal: FitnessGoal,
                              estimatedExerciseKcal: Double = 0, adjustment: Double = 0) -> CalorieTarget {
        let deficit = goalDeficit(goal: goal, tdee: tdee)
        let buffer = min(200, max(0, estimatedExerciseKcal) * 0.25)
        var value = tdee - deficit - buffer + adjustment
        var capApplied = false
        if value < tdee * (1 - maxDeficitRatio) { value = tdee * (1 - maxDeficitRatio); capApplied = true }
        let fl = floor(bmr: bmr, sex: sex)
        var floorApplied = false
        if value < fl { value = fl; floorApplied = true }
        let rounded = floorApplied ? Int((value / 10).rounded(.up)) * 10 : EnergyMath.round10(value)
        return CalorieTarget(tdee: tdee, goal: goal, goalDeficit: deficit, estimateBuffer: buffer, adjustment: adjustment,
                             recommended: rounded, floor: fl, floorApplied: floorApplied, capApplied: capApplied)
    }
}

// MARK: - 2-4 haftalık eğilim

public struct PerformancePoint: Equatable {
    public var date: Date
    public var exerciseId: String
    public var estimatedOneRepMax: Double
    public init(date: Date, exerciseId: String, estimatedOneRepMax: Double) {
        self.date = date; self.exerciseId = exerciseId; self.estimatedOneRepMax = estimatedOneRepMax
    }
}

public struct TrendAssessment: Equatable {
    public enum Status: String, Equatable {
        case insufficientData, onTrack, tooFast, tooSlow
    }
    public var status: Status
    public var spanDays: Int
    public var weighIns: Int
    /// % vücut ağırlığı / hafta
    public var weeklyRatePct: Double?
    public var weeklyRateKg: Double?
    public var waistChangeCm: Double?
    public var performanceChangePct: Double?
    /// Önerilen kalori değişikliği (+ daha fazla yemek). 0 = değişiklik yok.
    public var suggestedDelta: Int
    /// Öneri uygulanabilir mi (yeterli veri, son düzeltmeden 14 gün geçti)
    public var canApply: Bool
    public var reasons: [String]
}

public enum AdaptiveEnergy {
    public static let windowDays = 28
    public static let minSpanDays = 14
    public static let minWeighIns = 4
    public static let minDaysBetweenAdjustments = 14
    public static let maxTotalAdjustment = 500.0

    public static func slopePerDay(_ points: [DatedValue]) -> Double? {
        guard points.count >= 2, let t0 = points.map(\.date).min() else { return nil }
        let xs = points.map { $0.date.timeIntervalSince(t0) / 86400 }
        let ys = points.map(\.value)
        let mx = xs.reduce(0, +) / Double(xs.count), my = ys.reduce(0, +) / Double(ys.count)
        let den = zip(xs, xs).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - mx) }
        guard den > 0 else { return nil }
        return zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) } / den
    }

    /// Hareket başına dönemin ilk ve ikinci yarısındaki ortalama tahmini 1RM karşılaştırması
    public static func performanceChange(_ points: [PerformancePoint], from: Date, to: Date) -> Double? {
        let mid = from.addingTimeInterval(to.timeIntervalSince(from) / 2)
        var changes: [Double] = []
        for (_, ps) in Dictionary(grouping: points.filter { $0.date >= from && $0.date <= to }, by: \.exerciseId) {
            let a = ps.filter { $0.date < mid }.map(\.estimatedOneRepMax)
            let b = ps.filter { $0.date >= mid }.map(\.estimatedOneRepMax)
            guard !a.isEmpty, !b.isEmpty else { continue }
            let ma = a.reduce(0, +) / Double(a.count), mb = b.reduce(0, +) / Double(b.count)
            guard ma > 0 else { continue }
            changes.append((mb / ma - 1) * 100)
        }
        guard changes.count >= 2 else { return nil }
        return changes.reduce(0, +) / Double(changes.count)
    }

    public static func assess(goal: FitnessGoal, weights: [DatedValue], waists: [DatedValue], performance: [PerformancePoint],
                              now: Date, lastAdjustmentAt: Date?, currentAdjustment: Double) -> TrendAssessment {
        let from = now.addingTimeInterval(-Double(windowDays) * 86400)
        let w = weights.filter { $0.date >= from && $0.date <= now }.sorted { $0.date < $1.date }
        let span = w.count >= 2 ? Int(w.last!.date.timeIntervalSince(w.first!.date) / 86400) : 0
        let wa = waists.filter { $0.date >= from && $0.date <= now }.sorted { $0.date < $1.date }
        let waistChange = wa.count >= 2 && wa.last!.date.timeIntervalSince(wa.first!.date) >= 10 * 86400
            ? wa.last!.value - wa.first!.value : nil
        let perf = performanceChange(performance, from: from, to: now)

        guard w.count >= minWeighIns, span >= minSpanDays, let slope = slopePerDay(w) else {
            return TrendAssessment(status: .insufficientData, spanDays: span, weighIns: w.count, weeklyRatePct: nil, weeklyRateKg: nil,
                                   waistChangeCm: waistChange, performanceChangePct: perf, suggestedDelta: 0, canApply: false,
                                   reasons: ["Eğilim için son 4 haftada en az \(minSpanDays) güne yayılmış \(minWeighIns) tartım gerekiyor (şu an \(w.count) tartım, \(span) gün). Kalori önerisi değiştirilmedi."])
        }
        let mean = w.map(\.value).reduce(0, +) / Double(w.count)
        let kgWeek = slope * 7
        let pct = kgWeek / mean * 100
        let range = goal.weeklyRatePct
        var reasons: [String] = [String(format: "Kilo eğilimi: haftada %+.2f kg (%%%+.2f). Hedef aralık: %%%.2f … %%%.2f.", kgWeek, pct, range.lowerBound, range.upperBound)]
        if let wc = waistChange { reasons.append(String(format: "Bel çevresi: %+.1f cm.", wc)) }
        if let pc = perf { reasons.append(String(format: "Antrenman performansı (tahmini 1RM): %%%+.1f.", pc)) }

        let waistDown = (waistChange ?? 0) <= -1
        let waistUp = (waistChange ?? 0) >= 1
        let perfDown = (perf ?? 0) <= -3
        var status: TrendAssessment.Status = .onTrack
        var delta = 0

        switch goal {
        case .fatLoss, .recomp:
            if pct < range.lowerBound {
                status = .tooFast; delta = goal == .fatLoss ? 150 : 100
                reasons.append("Kilo hedeften hızlı düşüyor; kas kaybını önlemek için biraz daha fazla yemek önerilir.")
            } else if perfDown, pct < 0 {
                status = .tooFast; delta = 100
                reasons.append("Açıkta antrenman performansı düşüyor; açığı azaltmak önerilir.")
            } else if pct > range.upperBound {
                if waistDown {
                    reasons.append("Kilo hedeften yavaş değişiyor ama bel azalıyor; değişiklik önerilmiyor.")
                } else {
                    status = .tooSlow; delta = goal == .fatLoss ? -150 : -100
                    reasons.append("Kilo ve bel beklenen yönde değişmiyor; küçük bir azaltma önerilir.")
                }
            } else {
                reasons.append(goal == .recomp && waistDown ? "Kilo dengede, bel azalıyor: rekompozisyon yolunda." : "Eğilim hedef aralığında.")
            }
        case .maintain:
            if pct < range.lowerBound { status = .tooFast; delta = 100; reasons.append("Kilo düşüyor; korumak için biraz artırma önerilir.") }
            else if pct > range.upperBound { status = .tooSlow; delta = -100; reasons.append("Kilo artıyor; korumak için biraz azaltma önerilir.") }
            else { reasons.append("Kilo dengede.") }
        case .gain:
            if pct > range.upperBound || (waistUp && (waistChange ?? 0) >= 1.5) {
                status = .tooFast; delta = -100
                reasons.append("Kilo/bel hızlı artıyor; yağ kazanımını sınırlamak için azaltma önerilir.")
            } else if pct < range.lowerBound, (perf ?? 0) < 2 {
                status = .tooSlow; delta = 150
                reasons.append("Kilo ve performans artmıyor; artırma önerilir.")
            } else { reasons.append("Eğilim hedef aralığında.") }
        }

        // Toplam düzeltme sınırı
        if delta != 0 {
            let next = currentAdjustment + Double(delta)
            if abs(next) > maxTotalAdjustment {
                delta = 0
                reasons.append("Toplam düzeltme sınırına (±\(Int(maxTotalAdjustment)) kcal) ulaşıldı; profil ve verileri gözden geçirin.")
            }
        }
        var canApply = delta != 0
        if let last = lastAdjustmentAt, now.timeIntervalSince(last) < Double(minDaysBetweenAdjustments) * 86400 {
            canApply = false
            if delta != 0 { reasons.append("Son düzeltmeden bu yana 14 gün geçmedi; önce yeni verinin etkisini bekleyin.") }
        }
        return TrendAssessment(status: status, spanDays: span, weighIns: w.count, weeklyRatePct: pct, weeklyRateKg: kgWeek,
                               waistChangeCm: waistChange, performanceChangePct: perf, suggestedDelta: delta, canApply: canApply,
                               reasons: reasons)
    }
}

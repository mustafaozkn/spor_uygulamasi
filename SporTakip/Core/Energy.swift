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

/// Enerji değerinin kaynağı. HİÇBİR değer doğrudan ölçülmüş kalori değildir:
/// Apple Health değerleri de cihazın sensör + algoritma tahminidir.
public enum EnergySource: String, Codable {
    /// Apple Health'in (iPhone/Apple Watch) kendi tahmini
    case device = "health_estimate"
    /// Uygulamanın formül / MET / adım tahmini
    case estimated
    public var title: String { self == .device ? "Apple Health tahmini" : "uygulama tahmini" }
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
        case .health: return "Apple Health aktif enerjisi (tahmini)"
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

/// Manuel adımın sınıfı: kullanıcı seçer, uygulama kendiliğinden spora saymaz.
public enum ManualStepCategory: String, Codable, CaseIterable, Identifiable {
    /// Gün içindeki yürüme, merdiven vb. → günlük harekete eklenir
    case movement
    /// Girilen bir spor aktivitesi sırasında atılan adımlar → enerjisi o aktivitenin içindedir
    case exercise
    public var id: String { rawValue }
    public var title: String { self == .movement ? "Günlük hareketlilik" : "Spor aktivitesi" }
    public var explanation: String {
        self == .movement
            ? "Günlük harekete eklenir (adım × adım uzunluğu × 0,5 kcal/kg/km)."
            : "Aynı gün girilen sporun parçasıdır; enerjisi o sporun içinde sayılır, adım toplamına eklenir."
    }
}

public struct ManualStepInput: Equatable, Identifiable {
    public var id: String
    public var steps: Double
    public var category: ManualStepCategory
    /// Başlangıç saati (biliniyorsa) – zaman çakışması kontrolü için
    public var start: Date?
    public var minutes: Int?

    public init(id: String, steps: Double, category: ManualStepCategory = .movement, start: Date? = nil, minutes: Int? = nil) {
        self.id = id; self.steps = steps; self.category = category; self.start = start; self.minutes = minutes
    }

    public var end: Date? {
        guard let start, let minutes, minutes > 0 else { return nil }
        return start.addingTimeInterval(Double(minutes) * 60)
    }
}

/// Zaman aralığı yardımcıları
public enum TimeWindow {
    public static func overlap(_ a: (Date, Date), _ b: (Date, Date)) -> TimeInterval {
        max(0, min(a.1, b.1).timeIntervalSince(max(a.0, b.0)))
    }

    /// Saatlik Apple Health aktif enerjisinden bir aralığa düşen pay (saat içinde eşit dağıldığı varsayılır).
    /// `hourly[i]` = günün i. saatindeki aktif enerji (kcal).
    public static func hourlySum(_ hourly: [Double], from: Date, to: Date) -> Double {
        guard to > from, !hourly.isEmpty else { return 0 }
        let dayStart = CalendarHelper.calendar.startOfDay(for: from)
        var total = 0.0
        for (i, v) in hourly.enumerated() where v > 0 {
            let hs = dayStart.addingTimeInterval(Double(i) * 3600)
            let ov = overlap((from, to), (hs, hs.addingTimeInterval(3600)))
            if ov > 0 { total += v * ov / 3600 }
        }
        return total
    }
}

// MARK: Dinlenme enerjisi

public enum RestingChoice: String, Codable {
    /// O günün Apple Health dinlenme enerjisi (tam ve yeterli veri)
    case healthDay
    /// Tamamlanmış, verisi yeterli günlerin Apple Health ortalaması
    case healthAverage
    /// Mifflin-St Jeor formülü
    case formula
}

public struct RestingSample: Equatable {
    public var kcal: Double?
    public var bmr: Double
    public var isComplete: Bool
    public var dataComplete: Bool
    public init(kcal: Double?, bmr: Double, isComplete: Bool, dataComplete: Bool) {
        self.kcal = kcal; self.bmr = bmr; self.isComplete = isComplete; self.dataComplete = dataComplete
    }
}

public struct RestingAnalysis: Equatable {
    /// Mifflin-St Jeor (her zaman ayrıca hesaplanır)
    public var formulaKcal: Double
    /// Karşılaştırılan Apple Health değeri (gün veya ortalama); yoksa nil
    public var healthKcal: Double?
    /// Ortalama kullanıldıysa gün sayısı
    public var healthDays: Int
    public var used: RestingChoice
    public var kcal: Double
    public var reason: String

    public var difference: Double? { healthKcal.map { $0 - formulaKcal } }
    public var differencePct: Double? { difference.map { $0 / formulaKcal * 100 } }
    /// Formül ile Apple Health arasında belirgin fark (≥ %10)
    public var isSignificant: Bool { abs(differencePct ?? 0) >= RestingEnergy.significantPct }
}

public enum RestingEnergy {
    public static let plausible: ClosedRange<Double> = 0.8 ... 1.25
    public static let significantPct = 10.0
    public static let minReferenceDays = 3

    public static func isPlausible(_ kcal: Double, bmr: Double) -> Bool { plausible.contains(kcal / bmr) }

    /// Ortalama yalnızca tamamlanmış, Apple Health verisi gün bittikten sonra okunmuş (eksiksiz) ve
    /// makul aralıktaki günlerden alınır. Devam eden gün, eksik gün ve verisi olmayan gün girmez.
    public static func reference(_ samples: [RestingSample]) -> (kcal: Double, days: Int)? {
        let ok = samples.compactMap { s -> Double? in
            guard s.isComplete, s.dataComplete, let k = s.kcal, isPlausible(k, bmr: s.bmr) else { return nil }
            return k
        }
        guard ok.count >= minReferenceDays else { return nil }
        return (ok.reduce(0, +) / Double(ok.count), ok.count)
    }

    public static func mifflinFormula(weightKg: Double, heightCm: Double, age: Int, sex: Sex) -> String {
        let c = sex == .male ? "+ 5" : "− 161"
        return "10 × \(EnergyCalculator.fmt(weightKg)) kg + 6,25 × \(EnergyCalculator.fmt(heightCm)) cm − 5 × \(age) yaş \(c)"
    }

    static func analyze(bmr: Double, dayHealth: Double?, dayUsable: Bool, reference: Double?, referenceDays: Int) -> RestingAnalysis {
        if dayUsable, let r = dayHealth {
            if isPlausible(r, bmr: bmr) {
                return RestingAnalysis(formulaKcal: bmr, healthKcal: r, healthDays: 0, used: .healthDay, kcal: r,
                                       reason: "O günün Apple Health dinlenme enerjisi kullanıldı (tam gün, makul aralıkta).")
            }
            return RestingAnalysis(formulaKcal: bmr, healthKcal: r, healthDays: 0, used: .formula, kcal: bmr,
                                   reason: "Apple Health dinlenme enerjisi (\(Int(r)) kcal) formülün %80–125 aralığı dışında; formül kullanıldı.")
        }
        if let ref = reference {
            return RestingAnalysis(formulaKcal: bmr, healthKcal: ref, healthDays: referenceDays, used: .healthAverage, kcal: ref,
                                   reason: "Bu günün dinlenme verisi tam değil; verisi eksiksiz \(referenceDays) tam günün Apple Health ortalaması kullanıldı.")
        }
        let why: String
        if let r = dayHealth, !dayUsable {
            why = "Apple Health dinlenme enerjisi (\(Int(r)) kcal) günün yalnızca bir kısmını kapsıyor; eksik veri kullanılmadı, formül kullanıldı."
        } else {
            why = "Apple Health dinlenme enerjisi yok (sıfır kabul edilmedi); Mifflin-St Jeor formülü kullanıldı."
        }
        return RestingAnalysis(formulaKcal: bmr, healthKcal: nil, healthDays: 0, used: .formula, kcal: bmr, reason: why)
    }
}

// MARK: Girdi / çıktı

public struct DayEnergyInput {
    public var profile: ProfileData
    /// O gün için kullanılacak vücut ağırlığı (ölçüm → Health → profil)
    public var weightKg: Double
    /// Kilonun kaynağı (açıklama ekranı için)
    public var weightSource: String
    public var phase: DayPhase
    public var hkSteps: Double?
    public var hkActiveKcal: Double?
    public var hkRestingKcal: Double?
    public var hkWorkouts: [HKWorkoutInfo]
    /// Saatlik Apple Health aktif enerjisi (24 değer); yoksa nil → zaman karşılaştırması yapılamaz
    public var hkActiveHourly: [Double]?
    /// Apple Health verisi gün bittikten sonra okundu mu? false → değerler günün yalnızca bir kısmını kapsar
    public var hkDataComplete: Bool
    public var manualSteps: [ManualStepInput]
    public var activities: [ActivityInput]
    /// Verisi eksiksiz tam günlerin Health dinlenme ortalaması
    public var restingReference: Double?
    public var restingReferenceDays: Int
    /// Son tam günlerin günlük hareket enerjisi ortalaması (egzersiz hariç); öngörü için
    public var typicalMovement: Double?
    public var typicalMovementDays: Int

    public init(profile: ProfileData, weightKg: Double? = nil, weightSource: String = "profil", phase: DayPhase,
                hkSteps: Double? = nil, hkActiveKcal: Double? = nil, hkRestingKcal: Double? = nil, hkWorkouts: [HKWorkoutInfo] = [],
                hkActiveHourly: [Double]? = nil, hkDataComplete: Bool = true,
                manualSteps: Double = 0, stepEntries: [ManualStepInput] = [],
                activities: [ActivityInput] = [], restingReference: Double? = nil, restingReferenceDays: Int = 0,
                typicalMovement: Double? = nil, typicalMovementDays: Int = 0) {
        self.profile = profile; self.weightKg = weightKg ?? profile.weightKg; self.weightSource = weightSource; self.phase = phase
        self.hkSteps = hkSteps; self.hkActiveKcal = hkActiveKcal; self.hkRestingKcal = hkRestingKcal; self.hkWorkouts = hkWorkouts
        self.hkActiveHourly = hkActiveHourly; self.hkDataComplete = hkDataComplete
        var entries = stepEntries
        if manualSteps > 0 { entries.append(ManualStepInput(id: "manual-total", steps: manualSteps)) }
        self.manualSteps = entries
        self.activities = activities; self.restingReference = restingReference; self.restingReferenceDays = restingReferenceDays
        self.typicalMovement = typicalMovement; self.typicalMovementDays = typicalMovementDays
    }

    public var manualStepTotal: Double { manualSteps.reduce(0) { $0 + $1.steps } }
}

public struct EnergyComponent: Equatable, Identifiable {
    public enum Status: String, Equatable {
        case counted, planned, includedInHealth, excluded, insideActivity
    }
    public var id: String
    public var label: String
    public var kcal: Double
    public var source: EnergySource
    public var status: Status
    public var detail: String?
    public var kind: ActivityKind?
    public var minutes: Int?
    /// Hesaplama formülü (sayılarla)
    public var formula: String?

    public init(id: String, label: String, kcal: Double, source: EnergySource, status: Status, detail: String? = nil,
                kind: ActivityKind? = nil, minutes: Int? = nil, formula: String? = nil) {
        self.id = id; self.label = label; self.kcal = kcal; self.source = source; self.status = status; self.detail = detail
        self.kind = kind; self.minutes = minutes; self.formula = formula
    }

    public var isCounted: Bool { status == .counted || status == .planned }
}

public struct StepBreakdown: Equatable {
    public var health: Double?
    /// Günlük harekete eklenen manuel adımlar
    public var manualMovement: Double
    /// "Spor aktivitesi" olarak sınıflanan manuel adımlar
    public var manualExercise: Double
    /// Apple Health antrenmanıyla aynı saatte olduğu için (cihaz kaydetmiş sayılarak) toplama eklenmeyen adımlar
    public var manualExcluded: Double
    public var total: Double?
}

public struct DayEnergyResult: Equatable {
    public var method: EnergyMethod
    public var phase: DayPhase
    public var bmr: Double
    public var resting: RestingAnalysis
    public var ree: EnergyComponent
    /// Egzersiz dışı günlük hareket (gerçekleşen / şimdiye kadar)
    public var movement: EnergyComponent
    /// Gün sonu için öngörülen hareket (tam günlerde movement ile aynı)
    public var projectedMovement: Double
    public var projectionDetail: String?
    /// Telefonun/saatin kaydedemediği gündelik hareket payı (tam gün değeri)
    public var unrecordedAllowance: Double
    public var activities: [EnergyComponent]
    /// Manuel adım kayıtları ve nasıl sayıldıkları
    public var stepComponents: [EnergyComponent]
    public var steps: StepBreakdown
    public var tef: Double
    /// Tam gün (veya gün sonu öngörüsü) toplam enerji harcaması
    public var tdee: Double
    /// Şimdiye kadar gerçekleşen aktif enerji (hareket + yapılan sporlar)
    public var activeSoFar: Double
    /// Apple Health verisi günün tamamını kapsıyor mu
    public var healthDataComplete: Bool
    public var notes: [String]

    public var totalSteps: Double? { steps.total }
    /// Adım toplamına giren manuel adımlar
    public var countedManualSteps: Double { steps.manualMovement + steps.manualExercise }
    public var exerciseKcal: Double { activities.filter(\.isCounted).reduce(0) { $0 + $1.kcal } }
    /// Uygulama tahmini spor enerjisi: güvenlik payı bundan hesaplanır
    public var estimatedExerciseKcal: Double {
        activities.filter { $0.isCounted && $0.source == .estimated }.reduce(0) { $0 + $1.kcal }
    }
    public var isProjection: Bool { phase != .complete || !healthDataComplete }
}

public enum EnergyCalculator {
    public static let tefRatio = 0.10
    /// Uyanık saatler (gün içi öngörü için): 07:00–23:00
    public static let wakingStartHour = 7.0
    public static let wakingHours = 16.0
    /// Aktif enerji, adım enerjisinin bu katından azsa yalnızca iPhone adımlarından geliyor sayılır (saat yok)
    public static let phoneOnlyRatio = 1.3

    /// Gün içinde geçen uyanık saat payı (0…1)
    public static func wakingShareElapsed(_ fraction: Double) -> Double {
        min(1, max(0, (fraction * 24 - wakingStartHour) / wakingHours))
    }

    public static func activityFormula(_ a: ActivityInput, weightKg kg: Double) -> String {
        if let o = a.kcalOverride { return "Elle girilen değer: \(Int(o.rounded())) kcal" }
        if a.precomputedKcal != nil { return "Kuvvet antrenmanı tahmini (süre, set/dinlenme dağılımı ve yoğunluk; kaldırılan hacim kullanılmaz)" }
        return "(MET \(fmt(a.kind.met(a.intensity))) − 1) × \(fmt(kg)) kg × \(fmt(Double(a.minutes) / 60)) sa"
    }

    public static func stepFormula(_ steps: Double, heightCm: Double, weightKg: Double) -> String {
        let stride = EnergyMath.strideMeters(heightCm: heightCm)
        return "\(Int(steps.rounded())) adım × \(String(format: "%.2f", stride)) m × 0,5 kcal/kg/km × \(fmt(weightKg)) kg"
    }

    public static func day(_ input: DayEnergyInput) -> DayEnergyResult {
        let p = input.profile
        let kg = input.weightKg
        let bmr = EnergyMath.bmr(weightKg: kg, heightCm: p.heightCm, age: p.age, sex: p.sex)
        var notes: [String] = []
        let isComplete = input.phase == .complete
        // Tam gün ama Health verisi gün bitmeden okunmuş → değerler eksik; öngörü gibi ele alınır
        let partialHealth = isComplete && !input.hkDataComplete
            && (input.hkSteps != nil || input.hkActiveKcal != nil || input.hkRestingKcal != nil)
        let healthDataComplete = !partialHealth
        if partialHealth {
            notes.append("Apple Health verisi gün bitmeden okunmuş; değerler eksik kabul edildi ve gün sonuna kadar öngörüldü.")
        }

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
        let hourly: [Double]? = method == .health ? input.hkActiveHourly : nil

        // --- Dinlenme enerjisi: formül her zaman ayrıca hesaplanır
        let resting = RestingEnergy.analyze(bmr: bmr, dayHealth: input.hkRestingKcal, dayUsable: isComplete && input.hkDataComplete,
                                            reference: isComplete && input.hkDataComplete ? nil : input.restingReference,
                                            referenceDays: input.restingReferenceDays)
        let mifflin = RestingEnergy.mifflinFormula(weightKg: kg, heightCm: p.heightCm, age: p.age, sex: p.sex)
        let ree: EnergyComponent
        switch resting.used {
        case .healthDay:
            ree = EnergyComponent(id: "ree", label: "Dinlenme enerjisi (Apple Health)", kcal: resting.kcal, source: .device,
                                  status: .counted, detail: resting.reason, formula: "Apple Health günlük dinlenme enerjisi toplamı")
        case .healthAverage:
            ree = EnergyComponent(id: "ree", label: "Dinlenme enerjisi (Apple Health ortalaması)", kcal: resting.kcal, source: .device,
                                  status: .counted, detail: resting.reason,
                                  formula: "Son \(resting.healthDays) tam günün Apple Health dinlenme enerjisi ortalaması")
        case .formula:
            ree = EnergyComponent(id: "ree", label: "Bazal metabolizma (Mifflin-St Jeor)", kcal: bmr, source: .estimated,
                                  status: .counted, detail: resting.reason, formula: mifflin)
        }
        if resting.isSignificant, let h = resting.healthKcal, let pct = resting.differencePct {
            notes.append("Apple Health dinlenme enerjisi (\(Int(h.rounded())) kcal) formülden %\(Int(abs(pct).rounded())) \(pct > 0 ? "yüksek" : "düşük") (formül: \(Int(bmr.rounded())) kcal).")
        }

        // --- Aktiviteler
        var comps: [EnergyComponent] = []
        var hkWorkoutKcal = 0.0
        var wornImpliedSteps = 0.0       // Health adımlarında bulunan spor adımları (adım yönteminde düşülür)
        var exerciseMinutes = 0.0
        var timed: [(index: Int, start: Date, end: Date)] = []   // çakışma kontrolü için sayılan manuel aktiviteler

        for w in input.hkWorkouts {
            exerciseMinutes += w.minutes
            wornImpliedSteps += (w.kind?.impliedStepsPerMinute(.moderate) ?? 0) * w.minutes
            if let k = w.activeKcal {
                hkWorkoutKcal += k
                comps.append(EnergyComponent(id: "hk-\(w.id)", label: w.name, kcal: k, source: .device, status: .counted,
                                             detail: method == .health ? "Apple Health antrenmanı – aktif enerjiden ayrıldı, bir kez sayıldı" : "Apple Health antrenmanı",
                                             kind: w.kind, minutes: Int(w.minutes.rounded()),
                                             formula: "Apple Health antrenman enerjisi (\(w.source ?? "cihaz") tahmini)"))
            } else {
                let est = EnergyMath.netKcal(met: (w.kind ?? .other).met(.moderate), weightKg: kg, minutes: w.minutes)
                comps.append(EnergyComponent(id: "hk-\(w.id)", label: w.name, kcal: est, source: .estimated,
                                             status: method == .health ? .includedInHealth : .counted,
                                             detail: method == .health ? "Apple Health aktif enerjisine dahil" : "Enerji kaydı yok; süreden tahmin",
                                             kind: w.kind, minutes: Int(w.minutes.rounded()),
                                             formula: "(MET \(fmt((w.kind ?? .other).met(.moderate))) − 1) × \(fmt(kg)) kg × \(fmt(w.minutes / 60)) sa"))
            }
        }

        for a in done {
            let kcal = a.estimatedNetKcal(weightKg: kg)
            let formula = activityFormula(a, weightKg: kg)
            if let wid = matches[a.id] {
                let name = input.hkWorkouts.first { $0.id == wid }?.name ?? "Apple Health"
                comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: .estimated, status: .excluded,
                                             detail: "Apple Health'le eşleşti (\(name)) – saatleri çakışıyor, tekrar sayılmadı",
                                             kind: a.kind, minutes: a.minutes, formula: formula))
                continue
            }
            exerciseMinutes += Double(a.minutes)
            // Health yöntemi + saat biliniyor + saatlik veri var: aynı saatlerde Health'in kaydettiği aktif enerji düşülür
            if let hourly, let s = a.start, let e = a.end {
                let recorded = TimeWindow.hourlySum(hourly, from: s, to: e)
                let extra = max(0, kcal - recorded)
                if extra < 1 {
                    comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: .estimated, status: .includedInHealth,
                                                 detail: "Aynı saatlerde Apple Health \(Int(recorded.rounded())) kcal aktif enerji kaydetmiş; aktivite zaten içinde",
                                                 kind: a.kind, minutes: a.minutes, formula: formula))
                    continue
                }
                let detail = recorded >= 1
                    ? "Tahmin \(Int(kcal.rounded())) − aynı saatlerde Apple Health'te kayıtlı \(Int(recorded.rounded())) = \(Int(extra.rounded())) kcal eklendi"
                    : "Bu saatlerde Apple Health aktif enerji kaydetmemiş; tahminin tamamı eklendi"
                comps.append(EnergyComponent(id: a.id, label: a.title, kcal: extra, source: .estimated, status: .counted,
                                             detail: detail, kind: a.kind, minutes: a.minutes, formula: formula))
                timed.append((comps.count - 1, s, e))
                continue
            }
            if a.deviceWorn, method != .profile {
                wornImpliedSteps += a.impliedSteps
                if method == .health {
                    comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: .estimated, status: .includedInHealth,
                                                 detail: "Cihaz üzerindeydi – Apple Health aktif enerjisine dahil", kind: a.kind,
                                                 minutes: a.minutes, formula: formula))
                    continue
                }
            }
            let detail = a.kcalOverride != nil ? "Elle düzeltilmiş tahmin" : "Net MET tahmini (\(a.intensity.title.lowercased()))"
            comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: .estimated, status: .counted,
                                         detail: detail, kind: a.kind, minutes: a.minutes, formula: formula))
            if let s = a.start, let e = a.end { timed.append((comps.count - 1, s, e)) }
        }

        // Manuel aktiviteler kendi aralarında çakışıyorsa ortak süre bir kez sayılır (dakika başı enerjisi yüksek olan tutulur)
        let byRate = timed.sorted { lhs, rhs in
            let l = comps[lhs.index], r = comps[rhs.index]
            return l.kcal / Double(max(l.minutes ?? 1, 1)) > r.kcal / Double(max(r.minutes ?? 1, 1))
        }
        var covered: [(Date, Date)] = []
        for t in byRate {
            let length = t.end.timeIntervalSince(t.start)
            guard length > 0 else { continue }
            let ov = covered.reduce(0) { $0 + TimeWindow.overlap((t.start, t.end), $1) }
            if ov > 0 {
                let factor = max(0, 1 - ov / length)
                let c = comps[t.index]
                comps[t.index].kcal = c.kcal * factor
                comps[t.index].detail = (c.detail.map { $0 + ". " } ?? "")
                    + "\(Int((ov / 60).rounded())) dk başka aktiviteyle çakıştı; ortak süre bir kez sayıldı"
                exerciseMinutes -= ov / 60
            }
            covered.append((t.start, t.end))
        }

        // Planlananlar: yalnızca tamamlanmamış günlerde ve aynı tür gerçekleşmediyse
        let doneKinds = Set(done.map(\.kind)).union(input.hkWorkouts.compactMap(\.kind))
        var plannedKcal = 0.0
        for a in input.activities where a.isPlanned {
            let kcal = a.estimatedNetKcal(weightKg: kg)
            let formula = activityFormula(a, weightKg: kg)
            if isComplete {
                comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: .estimated, status: .excluded,
                                             detail: "Planlanmıştı, yapılmadı olarak sayıldı", kind: a.kind, minutes: a.minutes, formula: formula))
            } else if doneKinds.contains(a.kind) {
                comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: .estimated, status: .excluded,
                                             detail: "Aynı türde aktivite gerçekleşti – plan tekrar sayılmadı", kind: a.kind,
                                             minutes: a.minutes, formula: formula))
            } else {
                plannedKcal += kcal
                exerciseMinutes += Double(a.minutes)
                comps.append(EnergyComponent(id: a.id, label: a.title, kcal: kcal, source: .estimated, status: .planned,
                                             detail: "Planlanan – gün sonu öngörüsüne eklendi", kind: a.kind, minutes: a.minutes, formula: formula))
            }
        }

        // --- Manuel adımlar: kullanıcının seçtiği sınıfa göre; spor içinde kendiliğinden sayılmaz
        var stepComps: [EnergyComponent] = []
        var movementStepsForEnergy = 0.0
        var manualMovementInTotal = 0.0
        var manualExerciseInTotal = 0.0
        var manualExcluded = 0.0
        var manualEnergy = 0.0
        let hkWindows = input.hkWorkouts.map { ($0.start, $0.end) }
        let activityWindows = timed.map { ($0.start, $0.end) }
        let hasSportThatDay = done.contains { matches[$0.id] == nil } || !input.hkWorkouts.isEmpty

        for e in input.manualSteps where e.steps > 0 {
            let formula = stepFormula(e.steps, heightCm: p.heightCm, weightKg: kg)
            var fHK = 0.0, fAct = 0.0, recordedInWindow = 0.0
            if let s = e.start, let en = e.end {
                let len = en.timeIntervalSince(s)
                fHK = min(1, hkWindows.reduce(0) { $0 + TimeWindow.overlap((s, en), $1) } / len)
                fAct = min(1 - fHK, activityWindows.reduce(0) { $0 + TimeWindow.overlap((s, en), $1) } / len)
                if let hourly { recordedInWindow = TimeWindow.hourlySum(hourly, from: s, to: en) * (1 - fHK) }
            }
            let excluded = e.steps * fHK
            manualExcluded += excluded
            let kept = e.steps - excluded
            switch e.category {
            case .movement:
                manualMovementInTotal += kept
                let energySteps = kept * (1 - fAct / max(1 - fHK, 0.0001))
                var kcal = EnergyMath.stepNetKcal(steps: max(0, energySteps), heightCm: p.heightCm, weightKg: kg)
                var parts: [String] = []
                if excluded > 0 { parts.append("\(Int(excluded.rounded())) adım Apple Health antrenmanıyla aynı saatte – cihaz kaydetmiş sayıldı") }
                if energySteps < kept - 0.5 { parts.append("\(Int((kept - energySteps).rounded())) adımın enerjisi çakışan aktivitenin içinde") }
                if recordedInWindow > 0, kcal > 0 {
                    let before = kcal
                    kcal = max(0, kcal - recordedInWindow)
                    parts.append("aynı saatlerde Apple Health'te kayıtlı \(Int(min(before, recordedInWindow).rounded())) kcal düşüldü")
                }
                manualEnergy += kcal
                movementStepsForEnergy += max(0, energySteps)
                stepComps.append(EnergyComponent(id: "steps-\(e.id)", label: "Manuel adım: \(Int(e.steps.rounded()))", kcal: kcal,
                                                 source: .estimated, status: kept > 0 ? .counted : .excluded,
                                                 detail: (["Günlük hareketlilik"] + parts).joined(separator: " · "),
                                                 minutes: e.minutes, formula: formula))
            case .exercise:
                manualExerciseInTotal += kept
                let kcal = EnergyMath.stepNetKcal(steps: kept, heightCm: p.heightCm, weightKg: kg)
                if hasSportThatDay {
                    stepComps.append(EnergyComponent(id: "steps-\(e.id)", label: "Manuel adım: \(Int(e.steps.rounded()))", kcal: kcal,
                                                     source: .estimated, status: .insideActivity,
                                                     detail: "Spor aktivitesi olarak işaretlendi – enerjisi o günkü spor kaydının içinde; adım toplamına eklendi",
                                                     minutes: e.minutes, formula: formula))
                } else {
                    let c = EnergyComponent(id: "steps-\(e.id)", label: "Spor adımları (manuel)", kcal: kcal, source: .estimated,
                                            status: .counted, detail: "Spor aktivitesi olarak işaretlendi; o gün başka spor kaydı yok, adımlardan tahmin edildi",
                                            kind: .walking, minutes: e.minutes, formula: formula)
                    stepComps.append(c)
                    comps.append(c)
                }
            }
        }
        let manualInTotal = manualMovementInTotal + manualExerciseInTotal
        let totalSteps: Double? = (input.hkSteps == nil && manualInTotal == 0) ? nil : (input.hkSteps ?? 0) + manualInTotal
        let stepBreakdown = StepBreakdown(health: input.hkSteps, manualMovement: manualMovementInTotal, manualExercise: manualExerciseInTotal,
                                          manualExcluded: manualExcluded, total: totalSteps)

        // --- Günlük hareket (egzersiz hariç)
        let elapsedShare: Double
        switch input.phase {
        case .complete: elapsedShare = 1
        case .inProgress(let f): elapsedShare = wakingShareElapsed(f)
        case .future: elapsedShare = 0
        }
        let livingBase = bmr * p.occupation.livingFactor * max(0, 1 - exerciseMinutes / (16 * 60))
        var movementKcal: Double
        var movementSource: EnergySource = .estimated
        var movementDetail: String
        var expectedMovement: Double
        var allowance = 0.0

        switch method {
        case .health:
            let hkMove = max(0, (input.hkActiveKcal ?? 0) - hkWorkoutKcal)
            // Saat yoksa (aktif enerji ≈ adım enerjisi) ayakta durma, ev işi vb. kaydedilemez → yaşam payı eklenir
            if let se = stepEnergyHK, (input.hkActiveKcal ?? 0) <= phoneOnlyRatio * se + 20 {
                allowance = livingBase
            }
            movementKcal = hkMove + manualEnergy + allowance * elapsedShare
            movementSource = manualEnergy > 0 || allowance > 0 ? .estimated : .device
            movementDetail = "Apple Health aktif enerjisi \(Int(input.hkActiveKcal ?? 0)) kcal"
                + (hkWorkoutKcal > 0 ? " − Health antrenmanları \(Int(hkWorkoutKcal))" : "")
                + (manualEnergy > 0 ? " + manuel adımlar \(Int(manualEnergy))" : "")
                + (allowance > 0 ? " + kaydedilemeyen hareket payı \(Int(allowance * elapsedShare))" : "")
            expectedMovement = input.typicalMovement ?? (bmr * (p.activityLevel.lifestyleFactor - 1))
        case .steps:
            let hkStepsNet = max(0, (input.hkSteps ?? 0) - wornImpliedSteps)
            let stepsEnergy = EnergyMath.stepNetKcal(steps: hkStepsNet + movementStepsForEnergy, heightCm: p.heightCm, weightKg: kg)
            allowance = livingBase
            movementKcal = allowance * elapsedShare + stepsEnergy
            movementDetail = "Kaydedilemeyen günlük hareket payı \(Int(allowance * elapsedShare)) + \(Int(hkStepsNet + movementStepsForEnergy)) adım \(Int(stepsEnergy)) kcal"
                + (wornImpliedSteps > 0 ? " (spor sırasındaki \(Int(min(wornImpliedSteps, input.hkSteps ?? 0))) adım sporun içinde sayıldı)" : "")
            expectedMovement = input.typicalMovement
                ?? (livingBase + EnergyMath.stepNetKcal(steps: Double(p.activityLevel.typicalSteps), heightCm: p.heightCm, weightKg: kg))
        case .profile:
            let lifestyle = bmr * (p.activityLevel.lifestyleFactor - 1)
            let fromManual = livingBase + manualEnergy
            if manualEnergy > 0, fromManual > lifestyle {
                allowance = livingBase
                movementKcal = fromManual
                movementDetail = "Kaydedilemeyen günlük hareket payı \(Int(livingBase)) + manuel \(Int(movementStepsForEnergy)) adım \(Int(manualEnergy)) kcal"
            } else {
                movementKcal = lifestyle
                movementDetail = "Profil: \(p.activityLevel.title) (BMR × \(String(format: "%.2f", p.activityLevel.lifestyleFactor - 1)), egzersiz hariç)"
                if manualEnergy > 0 { notes.append("Manuel adımlar profil seviyesinin içinde kaldı; ayrıca eklenmedi.") }
            }
            expectedMovement = input.typicalMovement ?? lifestyle
        }

        // --- Gün sonu öngörüsü: o ana kadar gerçekleşen + kalan uyanık saatler için beklenen hareket
        var projectedMovement = movementKcal
        var projectionDetail: String?
        if method != .profile, !isComplete || partialHealth {
            let base = input.typicalMovement != nil ? "son \(input.typicalMovementDays) tam günün ortalaması" : "profil seviyesi"
            if case .inProgress = input.phase {
                let remaining = 1 - elapsedShare
                projectedMovement = max(expectedMovement, movementKcal + expectedMovement * remaining)
                projectionDetail = "max(beklenen \(Int(expectedMovement)), şimdiye kadar \(Int(movementKcal)) + beklenen × kalan uyanık saat payı %\(Int((remaining * 100).rounded()))) – beklenen: \(base)"
            } else {
                projectedMovement = max(expectedMovement, movementKcal)
                projectionDetail = "max(beklenen \(Int(expectedMovement)), kaydedilen \(Int(movementKcal))) – beklenen: \(base)"
            }
            if projectedMovement > movementKcal + 0.5 {
                notes.append("Gün bitmediği için yalnızca o ana kadarki hareket kullanılmadı; kalan saatler \(base) ile öngörüldü.")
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
        notes.append("Tüm enerji değerleri tahminidir; Apple Health değerleri de cihazın tahminidir, doğrudan ölçülmüş kalori değildir.")

        return DayEnergyResult(method: method, phase: input.phase, bmr: bmr, resting: resting, ree: ree, movement: movement,
                               projectedMovement: projectedMovement, projectionDetail: projectionDetail, unrecordedAllowance: allowance,
                               activities: comps, stepComponents: stepComps, steps: stepBreakdown, tef: tef, tdee: tdee,
                               activeSoFar: activeSoFar, healthDataComplete: healthDataComplete, notes: notes)
    }

    public static func fmt(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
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
    /// Hedefe göre izin verilen en büyük toplam açık oranı
    public var maxDeficitRatio: Double

    /// TDEE − önerilen (toplam açık; negatifse fazla)
    public var totalDeficit: Int { EnergyMath.round10(tdee) - recommended }
    public var maintenance: Int { EnergyMath.round10(tdee) }
}

public enum CalorieTargets {
    /// Hedefe göre toplam açık sınırı (güvenlik payı ve onaylı düzeltmeler dahil)
    public static func maxDeficitRatio(_ goal: FitnessGoal) -> Double {
        switch goal {
        case .fatLoss: return 0.25
        case .recomp: return 0.15
        case .maintain: return 0.10
        case .gain: return 0.05
        }
    }

    /// Rekompozisyonda ölçülü açık: TDEE'nin %10'u, en fazla 300 kcal (haftada ≈ %0,25–0,5 kayıp)
    public static func goalDeficit(goal: FitnessGoal, tdee: Double) -> Double {
        switch goal {
        case .fatLoss: return min(500, 0.20 * tdee)
        case .recomp: return min(300, 0.10 * tdee)
        case .maintain: return 0
        case .gain: return -min(300, 0.10 * tdee)
        }
    }

    public static func goalDeficitRule(_ goal: FitnessGoal) -> String {
        switch goal {
        case .fatLoss: return "min(500, TDEE × %20)"
        case .recomp: return "min(300, TDEE × %10)"
        case .maintain: return "0"
        case .gain: return "−min(300, TDEE × %10)"
        }
    }

    /// Alt sınır: kas kazanımını korumak için yağ kaybı dışındaki hedeflerde BMR × 1,1
    public static func floor(bmr: Double, sex: Sex, goal: FitnessGoal = .fatLoss) -> Double {
        max(bmr * (goal == .fatLoss ? 1.0 : 1.1), sex == .male ? 1500 : 1200)
    }

    public static func target(tdee: Double, bmr: Double, sex: Sex, goal: FitnessGoal,
                              estimatedExerciseKcal: Double = 0, adjustment: Double = 0) -> CalorieTarget {
        let deficit = goalDeficit(goal: goal, tdee: tdee)
        let buffer = min(200, max(0, estimatedExerciseKcal) * 0.25)
        let ratio = maxDeficitRatio(goal)
        var value = tdee - deficit - buffer + adjustment
        var capApplied = false
        if value < tdee * (1 - ratio) { value = tdee * (1 - ratio); capApplied = true }
        let fl = floor(bmr: bmr, sex: sex, goal: goal)
        var floorApplied = false
        if value < fl { value = fl; floorApplied = true }
        let rounded = floorApplied ? Int((value / 10).rounded(.up)) * 10 : EnergyMath.round10(value)
        return CalorieTarget(tdee: tdee, goal: goal, goalDeficit: deficit, estimateBuffer: buffer, adjustment: adjustment,
                             recommended: rounded, floor: fl, floorApplied: floorApplied, capApplied: capApplied, maxDeficitRatio: ratio)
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

import Foundation

/// Hareketin takip tipi
public enum TrackingType: String, Codable, CaseIterable, Identifiable {
    /// Tekrar bazlı (varsayılan)
    case reps
    /// Süre bazlı (plank, esneme vb.)
    case time

    public var id: String { rawValue }
    public var title: String { self == .reps ? "Tekrar" : "Süre" }

    public static func parse(_ raw: String?) -> TrackingType? {
        guard let r = raw?.trimmingCharacters(in: .whitespaces).lowercased(), !r.isEmpty else { return nil }
        switch r {
        case "reps", "rep", "repetitions": return .reps
        case "time", "duration", "seconds", "timed": return .time
        default: return nil
        }
    }
}

/// Bir hareketin programdaki hedefi
public struct ExerciseTarget: Equatable {
    public var plannedSets: Int
    public var repsMin: Int
    public var repsMax: Int
    public var targetRIR: Double?
    public var tracking: TrackingType
    public var durationMin: Int?
    public var durationMax: Int?

    public init(plannedSets: Int, repsMin: Int, repsMax: Int, targetRIR: Double? = nil,
                tracking: TrackingType = .reps, durationMin: Int? = nil, durationMax: Int? = nil) {
        self.plannedSets = plannedSets; self.repsMin = repsMin; self.repsMax = repsMax; self.targetRIR = targetRIR
        self.tracking = tracking; self.durationMin = durationMin; self.durationMax = durationMax
    }
}

/// Bir antrenmandaki performans (yeniden eskiye sıralı listeler halinde verilir)
public struct SessionPerformance: Equatable {
    public var date: Date
    public var sets: [PerformedSet]
    public init(date: Date, sets: [PerformedSet]) { self.date = date; self.sets = sets }

    public var workingSets: [PerformedSet] { sets.filter(\.isCountedWorkingSet) }

    /// Antrenmandaki en iyi tahmini 1RM
    public var bestE1RM: Double? {
        let v = workingSets.map { Metrics.estimatedOneRepMax(weight: $0.weight ?? 0, reps: $0.reps ?? 0) }.max() ?? 0
        return v > 0 ? v : nil
    }
}

public struct ProgressionSuggestion: Equatable {
    public enum Decision: String, Equatable { case increase, hold, decrease, noData }
    public enum Trend: String, Equatable { case improving, stable, declining, insufficient }

    public var decision: Decision
    /// Son antrenmandaki baz (en düşük çalışma) ağırlığı, kg
    public var currentWeight: Double?
    /// Önerilen ağırlık, kg. nil ise ağırlık değişikliği önerilmiyor.
    public var suggestedWeight: Double?
    public var headline: String
    /// Önerinin gerekçeleri
    public var reasons: [String]
    public var trend: Trend

    /// Ağırlık değişikliği içeren ve kullanıcı onayı gerektiren öneri mi?
    public var hasWeightChange: Bool {
        guard let s = suggestedWeight, let c = currentWeight else { return false }
        return abs(s - c) > 0.001
    }
}

/// Progressive overload karar motoru. Hedef tekrar aralığı, hedef RIR, son antrenman,
/// geçmiş eğilim ve kullanılabilir ağırlıkları birlikte değerlendirir.
/// Ağırlık değişikliğini asla kendisi uygulamaz; yalnızca öneri üretir.
public enum ProgressionEngine {
    public static func evaluate(target: ExerciseTarget, history: [SessionPerformance], options: WeightOptions,
                                unit: WeightUnit = .kg) -> ProgressionSuggestion {
        let sessions = history.filter { !$0.workingSets.isEmpty }
        guard let last = sessions.first else {
            return ProgressionSuggestion(decision: .noData, currentWeight: nil, suggestedWeight: nil,
                                         headline: "Önceki kayıt yok. Hedef aralıkta zorlayan bir ağırlıkla başla.",
                                         reasons: [], trend: .insufficient)
        }
        let trend = self.trend(sessions)
        if target.tracking == .time { return evaluateTime(target: target, last: last, options: options, unit: unit, trend: trend) }

        let working = last.workingSets
        let reps = working.compactMap(\.reps)
        let weights = working.compactMap(\.weight).filter { $0 > 0 }
        let base = weights.min()
        let planned = max(1, target.plannedSets)
        let completed = working.count
        let rirs = working.compactMap(\.rir)
        let avgRIR = rirs.isEmpty ? nil : rirs.reduce(0, +) / Double(rirs.count)
        let w = { (kg: Double) in UnitFormat.weight(kg, unit: unit) }

        var reasons: [String] = []
        reasons.append("Son antrenman: \(summary(working, unit: unit)).")
        if let avgRIR, let t = target.targetRIR {
            reasons.append("Ortalama RIR \(WeightFormat.string((avgRIR * 10).rounded() / 10)), hedef \(WeightFormat.string(t)).")
        }
        switch trend {
        case .improving: reasons.append("Tahmini 1RM son antrenmanlarda yükseliyor.")
        case .declining: reasons.append("Tahmini 1RM son 3 antrenmandır düşüyor.")
        default: break
        }

        let allTop = completed >= planned && !reps.isEmpty && reps.allSatisfy { $0 >= target.repsMax }
        let anyBelow = reps.contains { $0 < target.repsMin }
        let tooHard: Bool = { guard let a = avgRIR, let t = target.targetRIR else { return false }; return a < t - 1 }()
        let easy: Bool = { guard let a = avgRIR, let t = target.targetRIR else { return false }; return a > t + 1 }()

        // 1) Üst sınıra ulaşıldı
        if allTop {
            if tooHard {
                reasons.insert("Bütün setlerde \(target.repsMax) tekrara ulaştın ama setler hedeften zor geçti.", at: 0)
                return ProgressionSuggestion(decision: .hold, currentWeight: base, suggestedWeight: base,
                                             headline: "Ağırlığı koru: üst sınır zorlanarak geçildi; bir antrenman daha aynı ağırlık.",
                                             reasons: reasons, trend: trend)
            }
            guard let base else {
                reasons.insert("Bütün setlerde \(target.repsMax) tekrara ulaşıldı.", at: 0)
                return ProgressionSuggestion(decision: .increase, currentWeight: nil, suggestedWeight: nil,
                                             headline: "Zorluğu artır: ek ağırlık veya daha zor bir varyasyon dene.",
                                             reasons: reasons, trend: trend)
            }
            reasons.insert("Bütün \(planned) çalışma setinde üst sınıra (\(target.repsMax)) ulaşıldı.", at: 0)
            if easy { reasons.append("Setler hedef RIR'den kolay geçti.") }
            if let next = options.next(above: base) {
                return ProgressionSuggestion(decision: .increase, currentWeight: base, suggestedWeight: next,
                                             headline: "Ağırlığı artır: \(w(base)) → \(w(next))",
                                             reasons: reasons, trend: trend)
            }
            reasons.append("Kullanılabilir ağırlık listesinde daha ağır seçenek yok.")
            return ProgressionSuggestion(decision: .hold, currentWeight: base, suggestedWeight: base,
                                         headline: "En ağır seçenektesin: tekrarları veya seti artır, tempo yavaşlat.",
                                         reasons: reasons, trend: trend)
        }

        // 2) Alt sınırın altında kalındı
        if anyBelow {
            let belowCount = reps.filter { $0 < target.repsMin }.count
            reasons.insert("\(belowCount) set alt sınırın (\(target.repsMin)) altında kaldı.", at: 0)
            let previousAlsoBelow: Bool = {
                guard sessions.count > 1, let base else { return false }
                let prev = sessions[1].workingSets
                let prevBase = prev.compactMap(\.weight).filter { $0 > 0 }.min() ?? 0
                return prevBase >= base - 0.001 && prev.contains { ($0.reps ?? 0) < target.repsMin }
            }()
            let shouldDecrease = previousAlsoBelow || trend == .declining || (tooHard && belowCount >= max(1, planned / 2 + 1))
            if shouldDecrease, let base, let lower = options.reduced(from: base, byFraction: 0.1) {
                if previousAlsoBelow { reasons.append("Önceki antrenmanda da aynı ağırlıkta alt sınırın altında kalındı.") }
                if tooHard { reasons.append("Setler hedef RIR'den belirgin şekilde zor geçti.") }
                return ProgressionSuggestion(decision: .decrease, currentWeight: base, suggestedWeight: lower,
                                             headline: "Ağırlığı azalt: \(w(base)) → \(w(lower))",
                                             reasons: reasons, trend: trend)
            }
            reasons.append("Tek seferlik bir düşüş olabilir; bir antrenman daha aynı ağırlıkla dene.")
            return ProgressionSuggestion(decision: .hold, currentWeight: base, suggestedWeight: base,
                                         headline: base.map { "Ağırlığı koru (\(w($0))), tekrarları hedef aralığa taşı." } ?? "Tekrarları hedef aralığa taşı.",
                                         reasons: reasons, trend: trend)
        }

        // 3) Hedef aralıkta, üst sınıra henüz ulaşılmadı
        let missing = max(0, planned - completed)
        let toGo = reps.reduce(0) { $0 + max(0, target.repsMax - $1) } + missing * target.repsMax
        if missing > 0 { reasons.insert("\(missing) planlı set tamamlanmadı.", at: 0) }
        if easy { reasons.append("Setler kolay geçti; tekrarları zorla.") }
        if trend == .declining { reasons.append("Toparlanmaya (uyku, beslenme) dikkat et.") }
        let prefix = base.map { "Ağırlığı koru (\(w($0)))" } ?? "Devam"
        return ProgressionSuggestion(decision: .hold, currentWeight: base, suggestedWeight: base,
                                     headline: "\(prefix): üst sınıra (\(planned)×\(target.repsMax)) \(toGo) tekrar kaldı.",
                                     reasons: reasons, trend: trend)
    }

    static func evaluateTime(target: ExerciseTarget, last: SessionPerformance, options: WeightOptions,
                             unit: WeightUnit, trend: ProgressionSuggestion.Trend) -> ProgressionSuggestion {
        let working = last.workingSets
        let durations = working.compactMap(\.durationSeconds)
        let base = working.compactMap(\.weight).filter { $0 > 0 }.min()
        let planned = max(1, target.plannedSets)
        let maxT = target.durationMax ?? target.durationMin ?? 0
        let minT = target.durationMin ?? 0
        var reasons = ["Son antrenman: " + durations.map { "\($0) sn" }.joined(separator: ", ") + "."]
        if maxT > 0, working.count >= planned, durations.count == working.count, durations.allSatisfy({ $0 >= maxT }) {
            reasons.insert("Bütün setlerde hedef süreye (\(maxT) sn) ulaşıldı.", at: 0)
            if let base, let next = options.next(above: base) {
                return ProgressionSuggestion(decision: .increase, currentWeight: base, suggestedWeight: next,
                                             headline: "Ağırlığı artır: \(UnitFormat.weight(base, unit: unit)) → \(UnitFormat.weight(next, unit: unit))",
                                             reasons: reasons, trend: trend)
            }
            return ProgressionSuggestion(decision: .increase, currentWeight: base, suggestedWeight: nil,
                                         headline: "Zorluğu artır: süreyi uzat veya daha zor bir varyasyon dene.",
                                         reasons: reasons, trend: trend)
        }
        if minT > 0, durations.contains(where: { $0 < minT }) {
            reasons.insert("Bazı setler hedef sürenin (\(minT) sn) altında kaldı.", at: 0)
            return ProgressionSuggestion(decision: .hold, currentWeight: base, suggestedWeight: base,
                                         headline: "Aynı zorlukta devam et, süreyi hedef aralığa taşı.", reasons: reasons, trend: trend)
        }
        return ProgressionSuggestion(decision: .hold, currentWeight: base, suggestedWeight: base,
                                     headline: maxT > 0 ? "Devam: hedef \(maxT) sn." : "Devam.", reasons: reasons, trend: trend)
    }

    /// En az 3 antrenmanın en iyi tahmini 1RM değerlerinden eğilim
    static func trend(_ sessions: [SessionPerformance]) -> ProgressionSuggestion.Trend {
        let values = sessions.prefix(4).compactMap(\.bestE1RM)
        guard values.count >= 3 else { return .insufficient }
        // values: yeniden eskiye
        let recent = Array(values.prefix(3))
        if recent[0] < recent[1] - 0.01 && recent[1] < recent[2] - 0.01 { return .declining }
        if recent[0] > recent[1] + 0.01 && recent[1] >= recent[2] - 0.01 { return .improving }
        let first = values.last!, latest = values.first!
        if latest > first * 1.02 { return .improving }
        return .stable
    }

    static func summary(_ sets: [PerformedSet], unit: WeightUnit) -> String {
        let weights = Set(sets.compactMap(\.weight))
        if weights.count == 1, let w = weights.first, w > 0 {
            return "\(UnitFormat.weight(w, unit: unit)) × " + sets.compactMap { $0.reps.map(String.init) }.joined(separator: ", ")
        }
        return sets.map { s in
            let w = s.weight.map { UnitFormat.number($0, unit: unit) } ?? "–"
            return "\(w)×\(s.reps.map(String.init) ?? "–")"
        }.joined(separator: ", ")
    }
}

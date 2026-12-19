import Foundation

/// Tek bir setin veritabanından bağımsız özeti.
public struct PerformedSet: Equatable {
    public var weight: Double?
    public var reps: Int?
    public var rir: Double?
    public var isWarmup: Bool
    public var isCompleted: Bool
    /// Süre bazlı setlerde süre (sn)
    public var durationSeconds: Int?

    public init(weight: Double?, reps: Int?, rir: Double? = nil, isWarmup: Bool = false, isCompleted: Bool = true,
                durationSeconds: Int? = nil) {
        self.weight = weight; self.reps = reps; self.rir = rir; self.isWarmup = isWarmup; self.isCompleted = isCompleted
        self.durationSeconds = durationSeconds
    }

    public var isCountedWorkingSet: Bool { isCompleted && !isWarmup && ((reps ?? 0) > 0 || (durationSeconds ?? 0) > 0) }
}

public struct ProgressionAdvice: Equatable {
    public enum Kind: Equatable {
        /// Bütün çalışma setlerinde üst tekrar sınırına ulaşıldı → ağırlık artır.
        case increaseWeight(from: Double, to: Double)
        /// Ağırlıksız hareket: üst sınıra ulaşıldı → zorlaştırma önerisi.
        case increaseDifficulty
        /// Hedef aralıkta, aynı ağırlıkla tekrar artırmaya devam.
        case keepWeight(weight: Double?, repsToGo: Int)
        /// Bazı setler alt sınırın altında kaldı.
        case belowRange(weight: Double?)
        /// Önceki veri yok.
        case noHistory
    }
    public var kind: Kind
    public var message: String
}

public enum Progression {
    /// Progressive overload önerisi.
    /// - Parameters:
    ///   - lastSets: Hareketin son tamamlanmış antrenmanındaki setleri.
    ///   - plannedSets: Programdaki çalışma seti sayısı.
    ///   - increment: Ekipmana göre ağırlık artış adımı.
    public static func advice(lastSets: [PerformedSet], plannedSets: Int, repsMin: Int, repsMax: Int,
                              increment: Double, unit: String = "kg") -> ProgressionAdvice {
        let working = lastSets.filter(\.isCountedWorkingSet)
        guard !working.isEmpty else {
            return ProgressionAdvice(kind: .noHistory, message: "Önceki kayıt yok. Hedef aralıkta zorlayan bir ağırlık seç.")
        }
        let reps = working.compactMap(\.reps)
        let weights = working.compactMap(\.weight).filter { $0 > 0 }
        // Baz ağırlık: çalışma setlerinde kullanılan en düşük ağırlık (tüm setler bu ağırlıkla yapılabildi)
        let baseWeight = weights.min()
        let required = max(plannedSets, 1)
        let allAtTop = working.count >= required && reps.allSatisfy { $0 >= repsMax }
        // Üst sınır kontrolünde yalnızca baz ağırlıkla ya da üstünde yapılan setler sayılır
        if allAtTop {
            if let w = baseWeight {
                let next = roundToStep(w + increment, step: increment > 0 ? min(increment, 0.5) : 0.5)
                return ProgressionAdvice(kind: .increaseWeight(from: w, to: next),
                                         message: "Bütün setlerde \(repsMax) tekrara ulaştın. \(format(w)) → \(format(next)) \(unit) dene.")
            }
            return ProgressionAdvice(kind: .increaseDifficulty,
                                     message: "Bütün setlerde \(repsMax) tekrara ulaştın. Ek ağırlık ya da daha zor bir varyasyon dene.")
        }
        if let minReps = reps.min(), minReps < repsMin {
            return ProgressionAdvice(kind: .belowRange(weight: baseWeight),
                                     message: "Bazı setler \(repsMin) tekrarın altında kaldı. Ağırlığı koruyup tekrarları hedef aralığa taşı.")
        }
        let missing = working.count < required ? (required - working.count) * repsMax : 0
        let toGo = reps.reduce(0) { $0 + max(0, repsMax - $1) } + missing
        let wText = baseWeight.map { "\(format($0)) \(unit) ile " } ?? ""
        return ProgressionAdvice(kind: .keepWeight(weight: baseWeight, repsToGo: toGo),
                                 message: "\(wText)devam: üst sınıra (\(required)×\(repsMax)) \(toGo) tekrar kaldı.")
    }

    public static func roundToStep(_ value: Double, step: Double) -> Double {
        guard step > 0 else { return value }
        return (value / step).rounded() * step
    }

    public static func format(_ w: Double) -> String { WeightFormat.string(w) }
}

/// Önceki ve güncel performans karşılaştırması.
public struct PerformanceComparison: Equatable {
    public var previousVolume: Double
    public var currentVolume: Double
    public var previousTopWeight: Double?
    public var currentTopWeight: Double?
    public var previousTotalReps: Int
    public var currentTotalReps: Int

    public var volumeDelta: Double { currentVolume - previousVolume }
    public var repsDelta: Int { currentTotalReps - previousTotalReps }
    public var topWeightDelta: Double? {
        guard let a = currentTopWeight, let b = previousTopWeight else { return nil }
        return a - b
    }

    public static func compare(previous: [PerformedSet], current: [PerformedSet]) -> PerformanceComparison {
        let p = previous.filter(\.isCountedWorkingSet)
        let c = current.filter(\.isCountedWorkingSet)
        return PerformanceComparison(previousVolume: Metrics.volume(p), currentVolume: Metrics.volume(c),
                                     previousTopWeight: p.compactMap(\.weight).max(), currentTopWeight: c.compactMap(\.weight).max(),
                                     previousTotalReps: p.compactMap(\.reps).reduce(0, +), currentTotalReps: c.compactMap(\.reps).reduce(0, +))
    }
}

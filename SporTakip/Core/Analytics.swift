import Foundation

// MARK: - Antrenman süre dağılımı

/// Süre hesabı için bir set. `startedAt` yalnızca kullanıcı seti başlattıysa vardır.
public struct TimedSet: Equatable {
    /// Aynı hareketi tanımlamak için anahtar (antrenmandaki hareket kaydının kimliği)
    public var exerciseKey: String
    public var startedAt: Date?
    public var completedAt: Date

    public init(exerciseKey: String, startedAt: Date?, completedAt: Date) {
        self.exerciseKey = exerciseKey; self.startedAt = startedAt; self.completedAt = completedAt
    }
}

/// Antrenman süresinin bileşenleri. Yalnızca gerçekten ölçülen değerler "ölçülen" alanlara yazılır.
/// Set başlangıcı bilinmeyen aralıklar (set + dinlenme birlikte) `unmeasured` olarak ayrı tutulur;
/// tahmin edilerek dinlenmeye veya set süresine dağıtılmaz.
public struct TimingBreakdown: Equatable {
    public var total: TimeInterval = 0
    /// Ölçülen set süreleri toplamı (başlat → bitir)
    public var setTime: TimeInterval = 0
    public var measuredSetCount = 0
    /// Ölçülen dinlenme: aynı hareketin önceki set bitişi → sonraki set başlangıcı
    public var rest: TimeInterval = 0
    public var restCount = 0
    /// Ölçülen hareket geçişi: bir hareketin son seti → diğer hareketin ilk set başlangıcı
    public var transition: TimeInterval = 0
    public var transitionCount = 0
    /// Ölçülemeyen aralıklar (set başlatılmadı; set süresi ve dinlenme ayrılamaz)
    public var unmeasured: TimeInterval = 0
    public var unmeasuredCount = 0
    /// Uzun aralar (eşikten uzun boşluklar)
    public var pauses: TimeInterval = 0
    public var pauseCount = 0

    /// Kalan süre: ilk setten önce, son setten sonra vb.
    public var other: TimeInterval { max(0, total - setTime - rest - transition - unmeasured - pauses) }

    public var averageRest: TimeInterval? { restCount > 0 ? rest / Double(restCount) : nil }
    public var averageSetTime: TimeInterval? { measuredSetCount > 0 ? setTime / Double(measuredSetCount) : nil }
    public var averageTransition: TimeInterval? { transitionCount > 0 ? transition / Double(transitionCount) : nil }
    public var averageUnmeasuredGap: TimeInterval? { unmeasuredCount > 0 ? unmeasured / Double(unmeasuredCount) : nil }
    public var hasMeasurements: Bool { measuredSetCount > 0 || restCount > 0 || transitionCount > 0 }
}

public enum SessionTiming {
    /// - Parameters:
    ///   - sets: Tamamlanmış setler (sıra önemli değil; tamamlanma zamanına göre sıralanır)
    ///   - sessionStart/sessionEnd: Antrenman başlangıç ve bitişi
    ///   - pauseThreshold: Bu süreden uzun boşluklar mola sayılır
    public static func breakdown(sets: [TimedSet], sessionStart: Date, sessionEnd: Date,
                                 pauseThreshold: TimeInterval = 15 * 60) -> TimingBreakdown {
        var b = TimingBreakdown()
        b.total = max(0, sessionEnd.timeIntervalSince(sessionStart))
        let ordered = sets.sorted { $0.completedAt < $1.completedAt }
        for (i, s) in ordered.enumerated() {
            if let start = s.startedAt, s.completedAt >= start {
                b.setTime += s.completedAt.timeIntervalSince(start)
                b.measuredSetCount += 1
            }
            guard i > 0 else { continue }
            let prev = ordered[i - 1]
            if let start = s.startedAt {
                let gap = max(0, start.timeIntervalSince(prev.completedAt))
                if gap > pauseThreshold { b.pauses += gap; b.pauseCount += 1 }
                else if prev.exerciseKey == s.exerciseKey { b.rest += gap; b.restCount += 1 }
                else { b.transition += gap; b.transitionCount += 1 }
            } else {
                let gap = max(0, s.completedAt.timeIntervalSince(prev.completedAt))
                if gap > pauseThreshold { b.pauses += gap; b.pauseCount += 1 }
                else { b.unmeasured += gap; b.unmeasuredCount += 1 }
            }
        }
        return b
    }
}

// MARK: - Vücut ölçüleri

public struct DatedValue: Equatable {
    public var date: Date
    public var value: Double
    public init(date: Date, value: Double) { self.date = date; self.value = value }
}

public enum BodyStats {
    /// Zaman bazlı kayan ortalama: her ölçüm için, o ölçüm ve öncesindeki `windowDays` gün içindeki
    /// ölçümlerin ortalaması. Düzensiz ölçüm aralıklarında da doğru çalışır.
    public static func movingAverage(_ points: [DatedValue], windowDays: Int = 7) -> [DatedValue] {
        let sorted = points.sorted { $0.date < $1.date }
        let window = TimeInterval(windowDays) * 86_400
        return sorted.map { p in
            let inWindow = sorted.filter { $0.date <= p.date && $0.date > p.date.addingTimeInterval(-window) }
            return DatedValue(date: p.date, value: inWindow.reduce(0) { $0 + $1.value } / Double(inWindow.count))
        }
    }

    /// Son değer ile `days` gün önceki (o tarihte veya öncesindeki son) değer arasındaki fark.
    /// `smoothed` true ise 7 günlük ortalama üzerinden hesaplanır. Yeterli veri yoksa nil.
    public static func change(_ points: [DatedValue], days: Int, smoothed: Bool, windowDays: Int = 7) -> Double? {
        let series = smoothed ? movingAverage(points, windowDays: windowDays) : points.sorted { $0.date < $1.date }
        guard let last = series.last else { return nil }
        let cutoff = last.date.addingTimeInterval(-TimeInterval(days) * 86_400)
        guard let base = series.last(where: { $0.date <= cutoff }) else { return nil }
        return last.value - base.value
    }
}

// MARK: - Kas grubu setleri

public struct MuscleSetInput: Equatable {
    public var primary: String
    public var secondary: [String]
    public var sets: Int
    public init(primary: String, secondary: [String], sets: Int) { self.primary = primary; self.secondary = secondary; self.sets = sets }
}

public struct MuscleSetSummary: Equatable, Identifiable {
    public var muscle: String
    /// Kasın birincil olarak çalıştığı set sayısı
    public var direct: Int
    /// İkincil kas olarak katkı (set × katsayı)
    public var indirect: Double
    public var id: String { muscle }
    public var total: Double { Double(direct) + indirect }
}

public enum MuscleStats {
    /// - Parameter indirectFactor: İkincil kas katkı katsayısı (varsayılan 0,5 set)
    public static func summarize(_ inputs: [MuscleSetInput], indirectFactor: Double = 0.5,
                                 normalize: (String) -> String = { $0 }) -> [MuscleSetSummary] {
        var direct: [String: Int] = [:]
        var indirect: [String: Double] = [:]
        for i in inputs where i.sets > 0 {
            let p = normalize(i.primary)
            direct[p, default: 0] += i.sets
            for s in Set(i.secondary.map(normalize)) where s != p && !s.isEmpty {
                indirect[s, default: 0] += Double(i.sets) * indirectFactor
            }
        }
        let keys = Set(direct.keys).union(indirect.keys)
        return keys.map { MuscleSetSummary(muscle: $0, direct: direct[$0] ?? 0, indirect: indirect[$0] ?? 0) }
            .sorted { $0.direct != $1.direct ? $0.direct > $1.direct : ($0.indirect != $1.indirect ? $0.indirect > $1.indirect : $0.muscle < $1.muscle) }
    }
}

// MARK: - Plan uyumu

public struct PlanAdherence: Equatable {
    public var planned: Int
    public var completed: Int
    /// Planlanıp yapılmayan setler
    public var skipped: Int { max(0, planned - completedTowardPlan) }
    /// Plan sayısını aşmayan tamamlanan setler
    public var completedTowardPlan: Int
    /// Plan dışı ek setler
    public var extra: Int { max(0, completed - completedTowardPlan) }
    public var ratio: Double? { planned > 0 ? Double(completedTowardPlan) / Double(planned) : nil }

    public init(planned: Int, completed: Int, completedTowardPlan: Int) {
        self.planned = planned; self.completed = completed; self.completedTowardPlan = completedTowardPlan
    }

    /// Hareket bazında (planlanan, tamamlanan) çiftlerinden toplam
    public static func combine(_ items: [(planned: Int, completed: Int)]) -> PlanAdherence {
        var p = 0, c = 0, toward = 0
        for i in items {
            p += i.planned
            c += i.completed
            toward += min(i.planned, i.completed)
        }
        return PlanAdherence(planned: p, completed: c, completedTowardPlan: toward)
    }
}

import Foundation

public enum WeightFormat {
    /// 30 → "30", 32.5 → "32,5", 31.25 → "31,25"
    public static func string(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        var s = String(format: "%.2f", rounded)
        while s.hasSuffix("0") { s.removeLast() }
        return s.replacingOccurrences(of: ".", with: ",")
    }

    /// Kullanıcı girişini (virgül veya nokta) sayıya çevirir.
    public static func parse(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty else { return nil }
        return Double(t)
    }

    public static func volume(_ v: Double) -> String {
        if v >= 10_000 { return String(format: "%.1f t", v / 1000).replacingOccurrences(of: ".", with: ",") }
        return "\(Int(v.rounded())) kg"
    }
}

public enum Metrics {
    /// Epley formülü ile tahmini 1 tekrar maksimum.
    public static func estimatedOneRepMax(weight: Double, reps: Int) -> Double {
        guard reps > 0, weight > 0 else { return 0 }
        if reps == 1 { return weight }
        return weight * (1 + Double(reps) / 30)
    }

    /// Kaldırılan ağırlık hacmi (ağırlık × tekrar). `loadMultiplier` dambıl başına girilen
    /// ağırlıklar için 2'dir (iki dambıl).
    public static func volume(_ sets: [PerformedSet], loadMultiplier: Double = 1) -> Double {
        sets.filter(\.isCountedWorkingSet).reduce(0) { $0 + ($1.weight ?? 0) * Double($1.reps ?? 0) } * loadMultiplier
    }

    /// Tamamlanma zamanlarından set arası dinlenme süreleri (saniye). 15 dakikadan uzun aralar
    /// (ör. antrenmana ara verme) sayılmaz.
    public static func restIntervals(completionTimes: [Date], maxGap: TimeInterval = 15 * 60) -> [TimeInterval] {
        let sorted = completionTimes.sorted()
        guard sorted.count > 1 else { return [] }
        var out: [TimeInterval] = []
        for i in 1..<sorted.count {
            let gap = sorted[i].timeIntervalSince(sorted[i - 1])
            if gap > 0 && gap <= maxGap { out.append(gap) }
        }
        return out
    }

    public static func durationText(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return "\(h) sa \(m) dk" }
        if m > 0 { return sec > 0 && m < 10 ? "\(m) dk \(sec) sn" : "\(m) dk" }
        return "\(sec) sn"
    }

    public static func clockText(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, sec) }
        return String(format: "%d:%02d", m, sec)
    }
}

/// Kişisel rekor özeti.
public struct PersonalRecords: Equatable {
    public struct SetRecord: Equatable { public var weight: Double; public var reps: Int; public var date: Date }
    public var heaviest: SetRecord?
    public var mostReps: SetRecord?
    public var bestEstimated1RM: (value: Double, record: SetRecord)?
    public var bestSetVolume: SetRecord?
    public var bestSessionVolume: (value: Double, date: Date)?
    /// Her ağırlık için en fazla tekrar (ağırlık azalan sırada).
    public var repsAtWeight: [(weight: Double, reps: Int, date: Date)]

    public static func == (a: PersonalRecords, b: PersonalRecords) -> Bool {
        a.heaviest == b.heaviest && a.mostReps == b.mostReps && a.bestEstimated1RM?.value == b.bestEstimated1RM?.value
            && a.bestSetVolume == b.bestSetVolume && a.bestSessionVolume?.value == b.bestSessionVolume?.value
            && a.repsAtWeight.count == b.repsAtWeight.count
    }

    /// - Parameter sessions: (tarih, setler) dizisi.
    public static func compute(sessions: [(date: Date, sets: [PerformedSet])]) -> PersonalRecords {
        var r = PersonalRecords(repsAtWeight: [])
        var byWeight: [Double: (Int, Date)] = [:]
        for s in sessions.sorted(by: { $0.date < $1.date }) {
            let working = s.sets.filter(\.isCountedWorkingSet)
            let vol = Metrics.volume(working)
            if vol > 0 && vol > (r.bestSessionVolume?.value ?? 0) { r.bestSessionVolume = (vol, s.date) }
            for set in working {
                let w = set.weight ?? 0
                let reps = set.reps ?? 0
                let rec = SetRecord(weight: w, reps: reps, date: s.date)
                if w > 0, w > (r.heaviest?.weight ?? 0) || (w == r.heaviest?.weight && reps > (r.heaviest?.reps ?? 0)) { r.heaviest = rec }
                if reps > (r.mostReps?.reps ?? 0) || (reps == r.mostReps?.reps && w > (r.mostReps?.weight ?? 0)) { r.mostReps = rec }
                let e = Metrics.estimatedOneRepMax(weight: w, reps: reps)
                if e > 0 && e > (r.bestEstimated1RM?.value ?? 0) { r.bestEstimated1RM = (e, rec) }
                if w * Double(reps) > 0 && w * Double(reps) > (r.bestSetVolume.map { $0.weight * Double($0.reps) } ?? 0) { r.bestSetVolume = rec }
                if w > 0, reps > (byWeight[w]?.0 ?? 0) { byWeight[w] = (reps, s.date) }
            }
        }
        r.repsAtWeight = byWeight.map { ($0.key, $0.value.0, $0.value.1) }.sorted { $0.weight > $1.weight }
        return r
    }
}

public enum CalendarHelper {
    /// Pazartesi ile başlayan Türkçe takvim.
    public static var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        c.minimumDaysInFirstWeek = 4
        c.locale = Locale(identifier: "tr_TR")
        return c
    }()

    public static func startOfWeek(_ date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    public static func startOfMonth(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
    }
}

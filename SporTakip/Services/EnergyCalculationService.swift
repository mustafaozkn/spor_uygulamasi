import Foundation
import SwiftData

/// Bir günün enerji özeti: girdi, sonuç, kalori hedefi ve kayıtlar
struct EnergyDay: Identifiable {
    var id: String { key }
    let key: String
    let date: Date
    let phase: DayPhase
    let input: DayEnergyInput
    let result: DayEnergyResult
    let target: CalorieTarget
    let health: DailyActivity?
    let manualSteps: [ManualStepEntry]
    let activities: [ManualActivity]

    var manualStepTotal: Int { manualSteps.reduce(0) { $0 + $1.steps } }
    var hasTraining: Bool { activities.contains { !$0.isPlanned } || !(health?.hkWorkouts.isEmpty ?? true) }
    var doneActivityMinutes: Int {
        activities.filter { !$0.isPlanned }.reduce(0) { $0 + $1.minutes }
    }
}

struct WeeklyEnergySummary {
    let from: Date
    let to: Date
    let days: Int
    let averageTDEE: Double
    let averageTarget: Double
    let averageSteps: Double?
    let trainingDays: Int
    let projectedDays: Int
}

/// SwiftData kayıtlarından günlük enerji girdisini kurar. Ağ erişimi yoktur; veri cihazdan çıkmaz.
struct EnergyCalculationService {
    let context: ModelContext
    var now: Date = .now

    /// Bugün öngörüsü için kaç tam güne bakılır
    static let historyDays = 14

    var profile: UserProfile { ActivityService.profile(context) }

    // MARK: Vücut ölçüleri

    /// O gün için kilo: o güne kadarki son ölçüm → Apple Health → profil
    func weightKg(on day: Date) -> Double { weight(on: day).kg }

    /// Kilo ve kaynağı (açıklama ekranı için)
    func weight(on day: Date) -> (kg: Double, source: String) {
        let end = ActivityDay.end(day)
        var d = FetchDescriptor<BodyMeasurement>(predicate: #Predicate<BodyMeasurement> { $0.date < end && $0.bodyWeight != nil },
                                                 sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 1
        if let m = (try? context.fetch(d))?.first, let w = m.bodyWeight, w > 0 { return (w, "son ölçüm (\(Fmt.day(m.date)))") }
        // Apple Health kapalıysa önbellekteki eski Health kilosu kullanılmaz
        guard profile.healthKitEnabled else { return (profile.weightKg, "profil") }
        var h = FetchDescriptor<DailyActivity>(predicate: #Predicate<DailyActivity> { $0.date < end && $0.hkBodyWeight != nil },
                                               sortBy: [SortDescriptor(\.date, order: .reverse)])
        h.fetchLimit = 1
        if let r = (try? context.fetch(h))?.first, let w = r.hkBodyWeight, w > 0 { return (w, "Apple Health (\(Fmt.day(r.date)))") }
        return (profile.weightKg, "profil")
    }

    /// Kilo serisi: manuel ölçümler öncelikli, ölçüm olmayan günlerde Apple Health
    func weightSeries(from: Date, to: Date) -> [DatedValue] {
        let ms = ((try? context.fetch(FetchDescriptor<BodyMeasurement>(predicate: #Predicate<BodyMeasurement> { $0.date >= from && $0.date < to })))) ?? []
        var byDay: [String: DatedValue] = [:]
        for m in ms { if let w = m.bodyWeight { byDay[ActivityDay.key(m.date)] = DatedValue(date: m.date, value: w) } }
        let hk = (try? context.fetch(FetchDescriptor<DailyActivity>(predicate: #Predicate<DailyActivity> { $0.date >= from && $0.date < to }))) ?? []
        for h in hk where profile.healthKitEnabled {
            if let w = h.hkBodyWeight, byDay[h.dayKey] == nil { byDay[h.dayKey] = DatedValue(date: ActivityService.anchor(h.date), value: w) }
        }
        return byDay.values.sorted { $0.date < $1.date }
    }

    func waistSeries(from: Date, to: Date) -> [DatedValue] {
        let ms = (try? context.fetch(FetchDescriptor<BodyMeasurement>(predicate: #Predicate<BodyMeasurement> { $0.date >= from && $0.date < to },
                                                                      sortBy: [SortDescriptor(\.date)]))) ?? []
        return ms.compactMap { m in m.waist.map { DatedValue(date: m.date, value: $0) } }
    }

    // MARK: Günler

    private struct Snapshot {
        var health: [String: DailyActivity] = [:]
        var steps: [String: [ManualStepEntry]] = [:]
        var activities: [String: [ManualActivity]] = [:]
    }

    private func snapshot(from: Date, to: Date) -> Snapshot {
        var s = Snapshot()
        let hk = (try? context.fetch(FetchDescriptor<DailyActivity>(predicate: #Predicate<DailyActivity> { $0.date >= from && $0.date < to }))) ?? []
        for h in hk { s.health[h.dayKey] = h }
        for e in ActivityService.steps(context, from: from, to: to) { s.steps[ActivityDay.key(e.date), default: []].append(e) }
        for a in ActivityService.activities(context, from: from, to: to) { s.activities[ActivityDay.key(a.date), default: []].append(a) }
        return s
    }

    private func makeInput(day: Date, phase: DayPhase, snap: Snapshot, profile p: ProfileData, healthOn: Bool) -> (DayEnergyInput, DailyActivity?, [ManualStepEntry], [ManualActivity]) {
        let key = ActivityDay.key(day)
        // Apple Health kapalıysa önbellek kullanılmaz (eski veriler hesaba girmez)
        let h = healthOn ? snap.health[key] : nil
        let steps = snap.steps[key] ?? []
        let acts = snap.activities[key] ?? []
        let w = weight(on: day)
        let input = DayEnergyInput(profile: p, weightKg: w.kg, weightSource: w.source, phase: phase,
                                   hkSteps: h?.hkSteps, hkActiveKcal: h?.hkActiveEnergy, hkRestingKcal: h?.hkRestingEnergy,
                                   hkWorkouts: h?.hkWorkouts ?? [], hkActiveHourly: h?.hkActiveHourly,
                                   // Tam günlerde veri gün bittikten sonra okunmadıysa eksik kabul edilir
                                   hkDataComplete: phase != .complete || (h?.isCompleteForDay ?? true),
                                   stepEntries: steps.map(\.input), activities: acts.map(\.input))
        return (input, h, steps, acts)
    }

    /// [from, to] aralığındaki günler (dahil). Tamamlanmamış günler son 14 tam günün ortalamasıyla öngörülür.
    func days(from: Date, to: Date) -> [EnergyDay] {
        let prof = profile
        let p = prof.data
        let healthOn = prof.healthKitEnabled
        let first = ActivityDay.start(from), last = ActivityDay.start(to)
        let histStart = ActivityDay.add(-Self.historyDays, to: min(first, ActivityDay.start(now)))
        let snap = snapshot(from: histStart, to: ActivityDay.end(last))

        var completeCache: [String: DayEnergyResult] = [:]
        func completeResult(_ day: Date) -> DayEnergyResult {
            let k = ActivityDay.key(day)
            if let r = completeCache[k] { return r }
            let r = EnergyCalculator.day(makeInput(day: day, phase: .complete, snap: snap, profile: p, healthOn: healthOn).0)
            completeCache[k] = r
            return r
        }

        var result: [EnergyDay] = []
        var day = first
        while day <= last {
            let phase = ActivityDay.phase(of: day, now: now)
            let made = makeInput(day: day, phase: phase, snap: snap, profile: p, healthOn: healthOn)
            var input = made.0
            let h = made.1, steps = made.2, acts = made.3
            var r = EnergyCalculator.day(input)
            if phase != .complete || !input.hkDataComplete {
                // Son 14 TAM gün (bu gün hariç). Yalnızca Apple Health verisi gün bittikten sonra okunmuş günler:
                // eksik okunmuş günler ve devam eden gün ortalamalara girmez.
                let anchor = min(day, ActivityDay.start(now))
                let histDays = (1...Self.historyDays).map { ActivityDay.add(-$0, to: anchor) }
                let histInputs = histDays.map { makeInput(day: $0, phase: .complete, snap: snap, profile: p, healthOn: healthOn).0 }
                let hist = histDays.map(completeResult)
                let same = hist.filter { $0.method == r.method && r.method != .profile && $0.healthDataComplete }
                if same.count >= 3 {
                    input.typicalMovement = same.map(\.movement.kcal).reduce(0, +) / Double(same.count)
                    input.typicalMovementDays = same.count
                }
                let samples = zip(histInputs, hist).map { i, res in
                    RestingSample(kcal: i.hkRestingKcal, bmr: res.bmr, isComplete: true, dataComplete: i.hkDataComplete)
                }
                if let ref = RestingEnergy.reference(samples) {
                    input.restingReference = ref.kcal
                    input.restingReferenceDays = ref.days
                }
                r = EnergyCalculator.day(input)
            }
            if phase == .complete { completeCache[ActivityDay.key(day)] = r }
            let t = CalorieTargets.target(tdee: r.tdee, bmr: r.bmr, sex: p.sex, goal: p.goal,
                                          estimatedExerciseKcal: r.estimatedExerciseKcal, adjustment: prof.calorieAdjustment)
            result.append(EnergyDay(key: ActivityDay.key(day), date: day, phase: phase, input: input, result: r, target: t,
                                    health: h, manualSteps: steps, activities: acts))
            day = ActivityDay.add(1, to: day)
        }
        return result
    }

    func day(_ date: Date) -> EnergyDay { days(from: date, to: date)[0] }

    /// Seçili gün dahil son 7 günün ortalaması
    func weekly(endingAt date: Date) -> WeeklyEnergySummary {
        let ds = days(from: ActivityDay.add(-6, to: date), to: date).filter { $0.phase != .future || ActivityDay.isSameDay($0.date, date) }
        return Self.summarize(ds)
    }

    static func summarize(_ ds: [EnergyDay]) -> WeeklyEnergySummary {
        let n = Double(max(ds.count, 1))
        let stepDays = ds.compactMap(\.result.totalSteps)
        return WeeklyEnergySummary(from: ds.first?.date ?? .now, to: ds.last?.date ?? .now, days: ds.count,
                                   averageTDEE: ds.reduce(0) { $0 + $1.result.tdee } / n,
                                   averageTarget: ds.reduce(0) { $0 + Double($1.target.recommended) } / n,
                                   averageSteps: stepDays.isEmpty ? nil : stepDays.reduce(0, +) / Double(stepDays.count),
                                   trainingDays: ds.filter(\.hasTraining).count,
                                   projectedDays: ds.filter { $0.phase != .complete }.count)
    }

    // MARK: Haftalık rapor

    static func reportDay(_ d: EnergyDay) -> ReportDay {
        let r = d.result
        var minutes: [ActivityKind: Int] = [:]
        let done = d.input.activities.filter { !$0.isPlanned }
        for a in done { minutes[a.kind, default: 0] += a.minutes }
        // Manuel kayıtla eşleşen Health antrenmanı ikinci kez sayılmaz
        let matched = Set(ActivityMatcher.match(done, d.input.hkWorkouts).values)
        for w in d.input.hkWorkouts where !matched.contains(w.id) { minutes[w.kind ?? .other, default: 0] += Int(w.minutes.rounded()) }
        return ReportDay(date: d.date, isComplete: d.phase == .complete, tdee: r.tdee, ree: r.ree.kcal, movement: r.projectedMovement,
                         exercise: r.exerciseKcal, estimatedExercise: r.estimatedExerciseKcal, tef: r.tef, target: d.target.recommended,
                         steps: r.totalSteps, method: r.method, isTrainingDay: d.hasTraining, minutesByKind: minutes)
    }

    /// `weekStart` haftasının raporu (Pazartesi–Pazar). Gelecek günler ve bugün ortalamaya girmez.
    func weeklyReport(weekOf date: Date) -> WeeklyReport {
        let start = CalendarHelper.startOfWeek(date)
        let end = ActivityDay.add(6, to: start)
        let lastDay = min(end, ActivityDay.start(now))
        let days = start <= lastDay ? self.days(from: start, to: lastDay).map(Self.reportDay) : []
        let prevStart = ActivityDay.add(-7, to: start)
        let previous = self.days(from: prevStart, to: ActivityDay.add(6, to: prevStart)).map(Self.reportDay)
        func change(_ series: [DatedValue]) -> Double? {
            guard series.count >= 2, let a = series.first, let b = series.last else { return nil }
            return b.value - a.value
        }
        let to = ActivityDay.end(end)
        let p = profile
        let bmr = EnergyMath.bmr(weightKg: weightKg(on: lastDay), heightCm: p.heightCm, age: p.age, sex: p.sex)
        // Eğilim yorumu yalnızca güncel (bu veya geçen) hafta için eklenir
        let recent = ActivityDay.end(end) >= ActivityDay.add(-7, to: now)
        return WeeklyReportBuilder.build(weekStart: start, weekEnd: end, days: days, previous: previous, profile: p.data, bmr: bmr,
                                         adjustment: p.calorieAdjustment,
                                         weightChange: change(weightSeries(from: start, to: to)),
                                         waistChange: change(waistSeries(from: start, to: to)),
                                         trendReasons: recent ? trend().reasons : [])
    }

    // MARK: Eğilim (2-4 hafta)

    func performancePoints(from: Date) -> [PerformancePoint] {
        HistoryService.finishedSessions(context).filter { $0.startedAt >= from }.flatMap { s in
            s.exercises.compactMap { se -> PerformancePoint? in
                let best = se.completedWorkingSets.compactMap { set -> Double? in
                    guard let w = set.weight, w > 0, let r = set.reps, r > 0 else { return nil }
                    return Metrics.estimatedOneRepMax(weight: w, reps: r)
                }.max()
                return best.map { PerformancePoint(date: s.startedAt, exerciseId: se.exerciseId, estimatedOneRepMax: $0) }
            }
        }
    }

    func trend() -> TrendAssessment {
        let from = ActivityDay.add(-AdaptiveEnergy.windowDays, to: now)
        let to = ActivityDay.end(now)
        let p = profile
        return AdaptiveEnergy.assess(goal: p.goal, weights: weightSeries(from: from, to: to), waists: waistSeries(from: from, to: to),
                                     performance: performancePoints(from: from), now: now,
                                     lastAdjustmentAt: p.adjustmentUpdatedAt, currentAdjustment: p.calorieAdjustment)
    }

    /// Yalnızca kullanıcı onayıyla çağrılır
    func applyAdjustment(_ delta: Int) {
        let p = profile
        p.calorieAdjustment += Double(delta)
        p.adjustmentUpdatedAt = now
        Persistence.save(context, "Kalori düzeltmesi")
    }

    func resetAdjustment() {
        let p = profile
        p.calorieAdjustment = 0
        p.adjustmentUpdatedAt = now
        Persistence.save(context, "Kalori düzeltmesi")
    }
}

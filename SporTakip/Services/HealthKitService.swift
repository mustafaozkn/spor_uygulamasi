import Foundation
import SwiftData
#if canImport(HealthKit)
import HealthKit
#endif

/// Apple Health erişimi – İSTEĞE BAĞLI ve YALNIZCA OKUMA.
/// * Apple Health'e hiçbir veri yazılmaz (paylaşım izni istenmez).
/// * Okunan veriler yalnızca cihazdaki SwiftData önbelleğine (DailyActivity) yazılır; hiçbir servise gönderilmez.
/// * Veri yoksa / izin verilmediyse değerler nil kalır (sıfır kabul edilmez).
@MainActor
@Observable
final class HealthKitService {
    static let shared = HealthKitService()

    private(set) var isSyncing = false
    private(set) var lastError: String?
    private(set) var lastSync: Date?

    #if canImport(HealthKit)
    private let store: HKHealthStore? = HKHealthStore.isHealthDataAvailable() ? HKHealthStore() : nil
    #endif

    var isAvailable: Bool {
        #if canImport(HealthKit)
        return store != nil
        #else
        return false
        #endif
    }

    #if canImport(HealthKit)
    private var readTypes: Set<HKObjectType> {
        [HKQuantityType(.stepCount), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.activeEnergyBurned),
         HKQuantityType(.basalEnergyBurned), HKQuantityType(.bodyMass), HKCategoryType(.sleepAnalysis), HKObjectType.workoutType()]
    }
    #endif

    /// Okuma izni ister. iOS gizlilik gereği okuma izninin verilip verilmediğini bildirmez;
    /// izin yoksa sorgular boş döner ve uygulama manuel kayıtlarla çalışmaya devam eder.
    func requestAuthorization() async -> Bool {
        #if canImport(HealthKit)
        guard let store else { lastError = "Bu cihazda Apple Health kullanılamıyor."; return false }
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
            lastError = nil
            return true
        } catch {
            lastError = "Apple Health izni alınamadı: \(error.localizedDescription)"
            return false
        }
        #else
        return false
        #endif
    }

    /// Son `days` günü (bugün dahil) okuyup önbelleğe yazar. Profilde Apple Health kapalıysa hiçbir şey yapmaz.
    func sync(context: ModelContext, days: Int = 14, endingAt end: Date = .now) async {
        guard !DemoMode.isActive, ActivityService.profile(context).healthKitEnabled, isAvailable, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        let from = ActivityDay.add(-(days - 1), to: end)
        let to = ActivityDay.end(end)
        do {
            let fetched = try await fetchDays(from: from, to: to)
            for (key, v) in fetched {
                let row = Self.row(for: key, date: v.date, context: context)
                row.hkSteps = v.steps
                row.hkDistanceKm = v.distanceKm
                row.hkActiveEnergy = v.active
                row.hkRestingEnergy = v.resting
                row.hkSleepHours = v.sleepHours
                row.hkBodyWeight = v.bodyWeight
                row.hkWorkouts = v.workouts
                row.hkActiveHourly = v.activeHourly
                row.lastSyncedAt = .now
            }
            Persistence.save(context, "Apple Health")
            lastSync = .now
            lastError = nil
        } catch {
            lastError = "Apple Health okunamadı: \(error.localizedDescription)"
        }
    }

    /// Geçmiş bir günü (ve öncesindeki 14 günü) gerektiğinde okur
    func syncIfNeeded(day: Date, context: ModelContext) async {
        let key = ActivityDay.key(day)
        let existing = (try? context.fetch(FetchDescriptor<DailyActivity>(predicate: #Predicate<DailyActivity> { $0.dayKey == key })))?.first
        let stale = existing?.lastSyncedAt.map { Date.now.timeIntervalSince($0) > 600 } ?? true
        let isPastComplete = ActivityDay.phase(of: day) == .complete && (existing?.lastSyncedAt.map { $0 >= ActivityDay.end(day) } ?? false)
        if stale && !isPastComplete { await sync(context: context, days: 15, endingAt: min(day, .now)) }
    }

    static func row(for key: String, date: Date, context: ModelContext) -> DailyActivity {
        if let r = (try? context.fetch(FetchDescriptor<DailyActivity>(predicate: #Predicate<DailyActivity> { $0.dayKey == key })))?.first { return r }
        let r = DailyActivity(dayKey: key, date: ActivityDay.start(date))
        context.insert(r)
        return r
    }

    /// Apple Health önbelleğini siler (Apple Health'teki veriye dokunmaz)
    static func clearCache(context: ModelContext) {
        for r in (try? context.fetch(FetchDescriptor<DailyActivity>())) ?? [] { context.delete(r) }
        Persistence.save(context, "Apple Health önbelleği")
    }

    // MARK: - Sorgular

    struct DayValues {
        var date: Date
        var steps: Double?
        var distanceKm: Double?
        var active: Double?
        var resting: Double?
        var sleepHours: Double?
        var bodyWeight: Double?
        var workouts: [HKWorkoutInfo] = []
        /// Saatlik aktif enerji (24 değer); günde hiç örnek yoksa nil
        var activeHourly: [Double]?
    }

    #if canImport(HealthKit)
    private func fetchDays(from: Date, to: Date) async throws -> [String: DayValues] {
        var out: [String: DayValues] = [:]
        var d = from
        while d < to { out[ActivityDay.key(d)] = DayValues(date: d); d = ActivityDay.add(1, to: d) }

        let steps = try await dailySums(.stepCount, unit: .count(), from: from, to: to)
        let dist = try await dailySums(.distanceWalkingRunning, unit: .meterUnit(with: .kilo), from: from, to: to)
        let active = try await dailySums(.activeEnergyBurned, unit: .kilocalorie(), from: from, to: to)
        let resting = try await dailySums(.basalEnergyBurned, unit: .kilocalorie(), from: from, to: to)
        for (k, v) in steps { out[k]?.steps = v }
        for (k, v) in dist { out[k]?.distanceKm = v }
        for (k, v) in active { out[k]?.active = v }
        for (k, v) in resting { out[k]?.resting = v }
        for (k, v) in try await hourlyActive(from: from, to: to) { out[k]?.activeHourly = v }
        for (k, v) in try await bodyMass(from: from, to: to) { out[k]?.bodyWeight = v }
        for (k, v) in try await sleep(from: from, to: to) { out[k]?.sleepHours = v }
        for w in try await workouts(from: from, to: to) { out[ActivityDay.key(w.start)]?.workouts.append(w) }
        return out
    }

    /// Günlük toplamlar. Örneği olmayan günler sözlükte YER ALMAZ → nil (sıfır değil).
    private func dailySums(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async throws -> [String: Double] {
        guard let store else { return [:] }
        let type = HKQuantityType(id)
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: predicate), options: .cumulativeSum,
            anchorDate: ActivityDay.start(from), intervalComponents: DateComponents(day: 1))
        let collection = try await descriptor.result(for: store)
        var out: [String: Double] = [:]
        collection.enumerateStatistics(from: from, to: to) { stats, _ in
            if let q = stats.sumQuantity() { out[ActivityDay.key(stats.startDate)] = q.doubleValue(for: unit) }
        }
        return out
    }

    /// Saatlik aktif enerji: aktivitelerin saatleriyle karşılaştırıp mükerrer sayımı önlemek için
    private func hourlyActive(from: Date, to: Date) async throws -> [String: [Double]] {
        guard let store else { return [:] }
        let type = HKQuantityType(.activeEnergyBurned)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: from, end: to)),
            options: .cumulativeSum, anchorDate: ActivityDay.start(from), intervalComponents: DateComponents(hour: 1))
        let collection = try await descriptor.result(for: store)
        var out: [String: [Double]] = [:]
        collection.enumerateStatistics(from: from, to: to) { stats, _ in
            guard let q = stats.sumQuantity() else { return }
            let key = ActivityDay.key(stats.startDate)
            let hour = ActivityDay.calendar.component(.hour, from: stats.startDate)
            var arr = out[key] ?? Array(repeating: 0, count: 24)
            if hour >= 0 && hour < 24 { arr[hour] += q.doubleValue(for: .kilocalorie()) }
            out[key] = arr
        }
        return out
    }

    private func bodyMass(from: Date, to: Date) async throws -> [String: Double] {
        guard let store else { return [:] }
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.bodyMass), predicate: predicate)],
                                                 sortDescriptors: [SortDescriptor(\.startDate)])
        var out: [String: Double] = [:]
        for s in try await descriptor.result(for: store) {
            out[ActivityDay.key(s.startDate)] = s.quantity.doubleValue(for: .gramUnit(with: .kilo))   // günün son tartımı
        }
        return out
    }

    /// Uyku, uyanılan güne yazılır (önceki gün 18:00 → bu gün 18:00). Kaynaklar çakışırsa birleşim alınır.
    private func sleep(from: Date, to: Date) async throws -> [String: Double] {
        guard let store else { return [:] }
        let start = from.addingTimeInterval(-6 * 3600)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: to)
        let descriptor = HKSampleQueryDescriptor(predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate)],
                                                 sortDescriptors: [SortDescriptor(\.startDate)])
        let asleep: Set<Int> = [HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue, HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                                HKCategoryValueSleepAnalysis.asleepDeep.rawValue, HKCategoryValueSleepAnalysis.asleepREM.rawValue]
        var intervals: [String: [(Date, Date)]] = [:]
        for s in try await descriptor.result(for: store) where asleep.contains(s.value) {
            let key = ActivityDay.key(s.endDate.addingTimeInterval(6 * 3600))
            intervals[key, default: []].append((s.startDate, s.endDate))
        }
        var out: [String: Double] = [:]
        for (k, list) in intervals {
            var total: TimeInterval = 0
            var cur: (Date, Date)?
            for iv in list.sorted(by: { $0.0 < $1.0 }) {
                if let c = cur, iv.0 <= c.1 { cur = (c.0, max(c.1, iv.1)) } else {
                    if let c = cur { total += c.1.timeIntervalSince(c.0) }
                    cur = iv
                }
            }
            if let c = cur { total += c.1.timeIntervalSince(c.0) }
            if total > 0 { out[k] = total / 3600 }
        }
        return out
    }

    private func workouts(from: Date, to: Date) async throws -> [HKWorkoutInfo] {
        guard let store else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [SortDescriptor(\.startDate)])
        return try await descriptor.result(for: store).map { w in
            let kind = Self.kind(w.workoutActivityType)
            let kcal = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())
            return HKWorkoutInfo(id: w.uuid.uuidString, kind: kind, name: kind?.title ?? "Antrenman (Apple Health)",
                                 start: w.startDate, end: w.endDate, activeKcal: kcal, source: w.sourceRevision.source.name)
        }
    }

    static func kind(_ t: HKWorkoutActivityType) -> ActivityKind? {
        switch t {
        case .volleyball: return .volleyball
        case .soccer: return .football
        case .basketball: return .basketball
        case .walking, .hiking: return .walking
        case .running: return .running
        case .cycling: return .cycling
        case .swimming: return .swimming
        case .tennis: return .tennis
        case .coreTraining: return .core
        case .flexibility, .yoga, .pilates, .mindAndBody, .cooldown: return .stretching
        case .traditionalStrengthTraining, .functionalStrengthTraining: return .strength
        default: return .other
        }
    }
    #else
    private func fetchDays(from: Date, to: Date) async throws -> [String: DayValues] { [:] }
    #endif
}

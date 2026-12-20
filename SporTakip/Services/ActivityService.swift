import Foundation
import SwiftData

/// Gün anahtarı ve gün sınırları (Pazartesi başlangıçlı Türkçe takvim)
enum ActivityDay {
    static var calendar: Calendar { CalendarHelper.calendar }

    static func start(_ d: Date) -> Date { calendar.startOfDay(for: d) }
    static func end(_ d: Date) -> Date { calendar.date(byAdding: .day, value: 1, to: start(d))! }
    static func add(_ days: Int, to d: Date) -> Date { calendar.date(byAdding: .day, value: days, to: start(d))! }

    static func key(_ d: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func isSameDay(_ a: Date, _ b: Date) -> Bool { calendar.isDate(a, inSameDayAs: b) }

    /// Bugün → tamamlanmamış; geçmiş → tam; gelecek → gelecek
    static func phase(of day: Date, now: Date = .now) -> DayPhase {
        let s = start(day), e = end(day)
        if now >= e { return .complete }
        if now < s { return .future }
        return .inProgress(elapsedFraction: now.timeIntervalSince(s) / e.timeIntervalSince(s))
    }
}

/// Profil, manuel adım ve aktivite kayıtları. Apple Health verisine yazmaz.
struct ActivityService {
    let context: ModelContext

    // MARK: Profil

    /// Profil yoksa kullanıcının başlangıç profiliyle oluşturulur.
    @discardableResult
    static func profile(_ ctx: ModelContext) -> UserProfile {
        if let p = (try? ctx.fetch(FetchDescriptor<UserProfile>()))?.first { return p }
        let p = UserProfile(.initial)
        ctx.insert(p)
        Persistence.save(ctx, "Profil")
        return p
    }

    var profile: UserProfile { Self.profile(context) }

    // MARK: Manuel adımlar

    @discardableResult
    func addSteps(_ steps: Int, on day: Date, source: ManualStepSource, minutes: Int? = nil, note: String = "",
                  category: ManualStepCategory = .movement, startTime: Date? = nil) -> ManualStepEntry? {
        guard steps > 0 else { return nil }
        let e = ManualStepEntry(date: Self.anchor(day), steps: steps, source: source, minutes: minutes, note: note,
                                category: category, startTime: startTime.map { Self.time($0, on: day) })
        context.insert(e)
        Persistence.save(context, "Manuel adım")
        return e
    }

    func updateSteps(_ e: ManualStepEntry, steps: Int, note: String, category: ManualStepCategory? = nil,
                     startTime: Date?? = nil, minutes: Int?? = nil) {
        guard steps > 0 else { deleteSteps(e); return }
        e.steps = steps
        e.note = note
        if let category { e.category = category }
        if let startTime { e.startTime = startTime.map { Self.time($0, on: e.date) } }
        if let minutes { e.minutes = minutes }
        Persistence.save(context, "Manuel adım")
    }

    func deleteSteps(_ e: ManualStepEntry) {
        context.delete(e)
        Persistence.save(context, "Manuel adım")
    }

    func steps(on day: Date) -> [ManualStepEntry] {
        Self.steps(context, from: ActivityDay.start(day), to: ActivityDay.end(day))
    }

    static func steps(_ ctx: ModelContext, from: Date, to: Date) -> [ManualStepEntry] {
        let d = FetchDescriptor<ManualStepEntry>(predicate: #Predicate<ManualStepEntry> { $0.date >= from && $0.date < to },
                                                 sortBy: [SortDescriptor(\.createdAt)])
        return (try? ctx.fetch(d)) ?? []
    }

    // MARK: Aktiviteler

    @discardableResult
    func addActivity(kind: ActivityKind, on day: Date, minutes: Int, intensity: Intensity, startTime: Date? = nil,
                     kcalOverride: Double? = nil, deviceWorn: Bool = false, isPlanned: Bool = false, note: String = "") -> ManualActivity {
        let a = ManualActivity(date: startTime ?? Self.anchor(day), startTime: startTime, minutes: max(1, minutes), kind: kind,
                               intensity: intensity, deviceWorn: deviceWorn, isPlanned: isPlanned, note: note)
        a.kcalOverride = kcalOverride
        context.insert(a)
        Persistence.save(context, "Aktivite")
        return a
    }

    func save(_ a: ManualActivity) {
        if let s = a.startTime { a.date = s }
        Persistence.save(context, "Aktivite")
    }

    func delete(_ a: ManualActivity) {
        context.delete(a)
        Persistence.save(context, "Aktivite")
    }

    func markDone(_ a: ManualActivity) {
        a.isPlanned = false
        Persistence.save(context, "Aktivite")
    }

    func activities(on day: Date) -> [ManualActivity] {
        Self.activities(context, from: ActivityDay.start(day), to: ActivityDay.end(day))
    }

    static func activities(_ ctx: ModelContext, from: Date, to: Date) -> [ManualActivity] {
        let d = FetchDescriptor<ManualActivity>(predicate: #Predicate<ManualActivity> { $0.date >= from && $0.date < to },
                                                sortBy: [SortDescriptor(\.date)])
        return (try? ctx.fetch(d)) ?? []
    }

    func toggleFavorite(_ kind: ActivityKind) {
        let p = profile
        var f = p.favoriteKinds
        if let i = f.firstIndex(of: kind) { f.remove(at: i) } else { f.append(kind) }
        p.favoriteKinds = f
        Persistence.save(context, "Favori")
    }

    /// Saat bilinmeyen kayıtlar günün ortasına (12:00) yazılır → saat dilimi kaymalarında gün değişmez.
    static func anchor(_ day: Date) -> Date {
        ActivityDay.calendar.date(bySettingHour: 12, minute: 0, second: 0, of: ActivityDay.start(day)) ?? day
    }

    /// `time`'ın saat/dakikasını `day` gününe taşır
    static func time(_ time: Date, on day: Date) -> Date {
        let c = ActivityDay.calendar.dateComponents([.hour, .minute], from: time)
        return ActivityDay.calendar.date(bySettingHour: c.hour ?? 12, minute: c.minute ?? 0, second: 0, of: ActivityDay.start(day)) ?? time
    }

    // MARK: SporTakip antrenmanları → aktivite kaydı

    static func kind(for session: WorkoutSession, _ ctx: ModelContext) -> ActivityKind {
        guard session.isHome else { return .strength }
        if let uid = session.programUID,
           let p = (try? ctx.fetch(FetchDescriptor<Program>()))?.first(where: { $0.uid == uid }) {
            switch RoutineType(rawValue: p.routineType) ?? .core {
            case .stretching, .mobility: return .stretching
            default: return .core
            }
        }
        return .core
    }

    static func strengthInput(for session: WorkoutSession) -> StrengthWorkoutInput {
        let t = session.timing
        let sets = session.completedWorkingSets
        let rirs = sets.compactMap(\.rir)
        return StrengthWorkoutInput(totalSeconds: t.total, setSeconds: t.setTime, measuredSetCount: t.measuredSetCount,
                                    restSeconds: t.rest + t.transition, pauseSeconds: t.pauses, completedSets: sets.count,
                                    averageRIR: rirs.isEmpty ? nil : rirs.reduce(0, +) / Double(rirs.count))
    }

    /// Bitirilen antrenmandan aktivite kaydı oluşturur/günceller. Kullanıcının elle düzelttiği kcal korunur.
    @discardableResult
    func syncWorkout(_ session: WorkoutSession) -> ManualActivity? {
        guard session.endedAt != nil else { return nil }
        let uid = session.uid
        let optionalUID: UUID? = uid
        let existing = (try? context.fetch(FetchDescriptor<ManualActivity>(predicate: #Predicate<ManualActivity> { $0.sessionUID == optionalUID })))?.first
        if session.completedWorkingSets.isEmpty && session.exercises.allSatisfy({ $0.sets.allSatisfy { !$0.isCompleted } }) {
            if let e = existing { context.delete(e); Persistence.save(context, "Aktivite") }
            return nil
        }
        let kind = Self.kind(for: session, context)
        let weight = EnergyCalculationService(context: context).weightKg(on: session.startedAt)
        let input = Self.strengthInput(for: session)
        let minutes: Int
        var estimated: Double?
        var note: String
        var intensity: Intensity
        if kind == .strength {
            let est = StrengthEstimator.estimate(input, weightKg: weight)
            minutes = max(1, est.minutes)
            estimated = est.netKcal
            intensity = est.intensity
            note = est.note
        } else {
            minutes = max(1, Int(((min(input.totalSeconds - input.pauseSeconds, 3 * 3600)) / 60).rounded()))
            intensity = .moderate
            estimated = EnergyMath.netKcal(met: kind.met(intensity), weightKg: weight, minutes: Double(minutes))
            note = "Toplam süre (\(minutes) dk) ve vücut ağırlığından tahmin edildi."
        }
        let a = existing ?? ManualActivity(date: session.startedAt, minutes: minutes, kind: kind)
        if existing == nil {
            a.sourceRaw = ActivityRecordSource.workout.rawValue
            a.sessionUID = uid
            context.insert(a)
        }
        a.date = session.startedAt
        a.startTime = session.startedAt
        a.minutes = minutes
        a.kind = kind
        if a.kcalOverride == nil { a.intensity = intensity }
        a.estimatedKcal = estimated
        a.estimateNote = note + " Yaklaşık bir tahmindir; kaldırılan ağırlık hacmi kullanılmaz."
        a.note = session.dayName.isEmpty ? session.programName : session.dayName
        Persistence.save(context, "Aktivite")
        return a
    }

    /// Kaydı olmayan bitmiş antrenmanlar için aktivite oluşturur; silinmiş antrenmanların kayıtlarını kaldırır.
    func backfillWorkouts(days: Int = 120, now: Date = .now) {
        let from = ActivityDay.add(-days, to: now)
        let sessions = HistoryService.finishedSessions(context).filter { $0.startedAt >= from }
        let workoutSource = ActivityRecordSource.workout.rawValue
        let records = (try? context.fetch(FetchDescriptor<ManualActivity>(predicate: #Predicate<ManualActivity> { $0.sourceRaw == workoutSource }))) ?? []
        let allSessionUIDs = Set(HistoryService.allSessions(context).map(\.uid))
        var changed = false
        for r in records {
            if let s = r.sessionUID, !allSessionUIDs.contains(s) { context.delete(r); changed = true }
        }
        let recorded = Set(records.compactMap(\.sessionUID))
        for s in sessions where !recorded.contains(s.uid) {
            syncWorkout(s)
        }
        if changed { Persistence.save(context, "Aktivite") }
    }
}

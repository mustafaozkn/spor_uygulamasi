import Foundation
import SwiftData

/// Geçmiş sorguları. Bütün bağlantılar exercise_id üzerinden kurulur; programdan bağımsızdır.
enum HistoryService {
    static func allSessions(_ ctx: ModelContext) -> [WorkoutSession] {
        let d = FetchDescriptor<WorkoutSession>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        return (try? ctx.fetch(d)) ?? []
    }

    static func finishedSessions(_ ctx: ModelContext) -> [WorkoutSession] {
        allSessions(ctx).filter(\.isFinished)
    }

    static func activeSession(_ ctx: ModelContext) -> WorkoutSession? {
        allSessions(ctx).first { !$0.isFinished }
    }

    static func exercise(_ id: String, _ ctx: ModelContext) -> Exercise? {
        let eid = id
        var d = FetchDescriptor<Exercise>(predicate: #Predicate<Exercise> { $0.exerciseId == eid })
        d.fetchLimit = 1
        return try? ctx.fetch(d).first
    }

    static func allExercises(_ ctx: ModelContext) -> [Exercise] {
        let d = FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.name)])
        return (try? ctx.fetch(d)) ?? []
    }

    /// Bir hareketin tamamlanmış antrenmanlardaki kayıtları (yeniden eskiye).
    /// - Parameter before: Yalnızca bu tarihten önce başlayan antrenmanlar (geçmiş düzenlerken kullanılır).
    static func performances(of exerciseId: String, _ ctx: ModelContext, excluding sessionUID: UUID? = nil,
                             before: Date? = nil) -> [SessionExercise] {
        let eid = exerciseId
        let d = FetchDescriptor<SessionExercise>(predicate: #Predicate<SessionExercise> { $0.exerciseId == eid })
        let all = (try? ctx.fetch(d)) ?? []
        return all.filter { se in
            guard let s = se.session, s.isFinished else { return false }
            if let sessionUID, s.uid == sessionUID { return false }
            if let before, s.startedAt >= before { return false }
            return se.sets.contains { $0.isCompleted }
        }
        .sorted { ($0.session?.startedAt ?? .distantPast) > ($1.session?.startedAt ?? .distantPast) }
    }

    static func lastPerformance(of exerciseId: String, _ ctx: ModelContext, excluding sessionUID: UUID? = nil, before: Date? = nil) -> SessionExercise? {
        performances(of: exerciseId, ctx, excluding: sessionUID, before: before).first
    }

    /// Hareketin en son kullanılan çalışma ağırlığı.
    static func lastUsedWeight(of exerciseId: String, _ ctx: ModelContext) -> Double? {
        for p in performances(of: exerciseId, ctx) {
            if let w = p.sortedSets.filter({ $0.kind == .working && $0.isCompleted }).compactMap(\.weight).last { return w }
        }
        return nil
    }

    /// Hareketin exercise_id'sine bağlı kaç antrenman kaydı var?
    static func sessionCount(for exerciseId: String, _ ctx: ModelContext) -> Int {
        performances(of: exerciseId, ctx).count
    }

    /// Önceki antrenmandaki eşleşen set (aynı tür ve sıra).
    static func previousSet(for set: SetEntry, in previous: SessionExercise?) -> SetEntry? {
        guard let previous, let current = set.exercise else { return nil }
        let sameKindCurrent = current.sortedSets.filter { $0.kind == set.kind }
        guard let index = sameKindCurrent.firstIndex(where: { $0.uid == set.uid }) else { return nil }
        let prevSets = previous.sortedSets.filter { $0.kind == set.kind && $0.isCompleted }
        return index < prevSets.count ? prevSets[index] : nil
    }

    static func progressionAdvice(for se: SessionExercise, previous: SessionExercise?) -> ProgressionAdvice {
        Progression.advice(lastSets: previous?.performedSets ?? [], plannedSets: se.plannedSets,
                           repsMin: se.repsMin, repsMax: se.repsMax,
                           increment: AppSettings.increment(for: se.equipment), unit: AppSettings.unit.symbol)
    }

    /// Gelişmiş ilerleme önerisi: tekrar aralığı, RIR, son performans ve trend birlikte
    /// değerlendirilir. Ağırlık değişikliği yalnızca kullanıcı "Uygula" derse yapılır.
    /// - Parameter includeOwnSession: true ise `se`'nin kendi antrenmanı da geçmişe dahil edilir
    ///   (hareket detayında "bir sonraki antrenman için" öneri).
    static func suggestion(for se: SessionExercise, _ ctx: ModelContext, before: Date? = nil,
                           includeOwnSession: Bool = false) -> ProgressionSuggestion {
        let perf = performances(of: se.exerciseId, ctx, excluding: includeOwnSession ? nil : se.session?.uid, before: before).prefix(5)
        let history = perf.map { SessionPerformance(date: $0.session?.startedAt ?? .distantPast, sets: $0.performedSets) }
        let ex = exercise(se.exerciseId, ctx)
        let options = ex?.weightOptions ?? WeightOptions(available: [], step: AppSettings.increment(for: se.equipment))
        return ProgressionEngine.evaluate(target: se.exerciseTarget, history: Array(history), options: options,
                                          unit: AppSettings.unit)
    }

    static func records(for exerciseId: String, _ ctx: ModelContext, excluding sessionUID: UUID? = nil) -> PersonalRecords {
        let perf = performances(of: exerciseId, ctx, excluding: sessionUID)
        return PersonalRecords.compute(sessions: perf.map { ($0.session?.startedAt ?? .distantPast, $0.performedSets) })
    }
}

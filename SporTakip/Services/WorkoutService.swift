import Foundation
import SwiftData
import SwiftUI

/// Antrenman oturumu işlemleri (başlatma, set ekleme, değiştirme, bitirme).
struct WorkoutService {
    let context: ModelContext

    // MARK: Başlatma

    func start(day: WorkoutDay) -> WorkoutSession {
        let program = day.program
        let session = WorkoutSession(programUID: program?.uid, programId: program?.programId,
                                     programName: program?.name ?? "", programVersion: day.version?.versionNumber,
                                     dayId: day.dayId, dayName: day.name)
        context.insert(session)
        for (i, te) in day.sortedExercises.enumerated() {
            let ex = HistoryService.exercise(te.exerciseId, context)
            let se = SessionExercise(order: i, exerciseId: te.exerciseId, name: ex?.name ?? te.name,
                                     muscleGroup: te.muscleGroup.isEmpty ? (ex?.muscleGroup ?? "") : te.muscleGroup,
                                     equipment: ex?.equipment ?? Equipment.infer(fromExerciseId: te.exerciseId),
                                     plannedSets: te.sets, repsMin: te.repsMin, repsMax: te.repsMax,
                                     restSeconds: te.restSeconds, targetRIR: te.targetRIR, templateEntryId: te.entryId,
                                     alternatives: te.alternatives, notes: te.notes)
            context.insert(se)
            se.session = session
            createPlannedSets(for: se, warmups: te.warmupSets, working: te.sets)
        }
        try? context.save()
        return session
    }

    func startEmpty() -> WorkoutSession {
        let session = WorkoutSession(programUID: nil, programId: nil, programName: "", programVersion: nil,
                                     dayId: nil, dayName: "Serbest antrenman")
        context.insert(session)
        try? context.save()
        return session
    }

    /// Planlanan setleri oluşturur. Çalışma setlerinin ağırlığı, hareketin son kullanılan
    /// ağırlığıyla önceden doldurulur (ağırlık artışı otomatik uygulanmaz).
    private func createPlannedSets(for se: SessionExercise, warmups: Int, working: Int) {
        let previous = HistoryService.lastPerformance(of: se.exerciseId, context, excluding: se.session?.uid)
        let prevWorking = previous?.sortedSets.filter { $0.kind == .working && $0.isCompleted } ?? []
        let lastWeight = prevWorking.compactMap(\.weight).last
        var order = 0
        for _ in 0..<max(0, warmups) {
            let s = SetEntry(order: order, kind: .warmup)
            context.insert(s); s.exercise = se
            order += 1
        }
        for i in 0..<max(1, working) {
            let w = i < prevWorking.count ? (prevWorking[i].weight ?? lastWeight) : lastWeight
            let s = SetEntry(order: order, kind: .working, weight: w)
            context.insert(s); s.exercise = se
            order += 1
        }
    }

    // MARK: Setler

    @discardableResult
    func addSet(to se: SessionExercise, kind: SetKind) -> SetEntry {
        let sameKind = se.sortedSets.filter { $0.kind == kind }
        let template = sameKind.last
        let set = SetEntry(order: 0, kind: kind, weight: template?.weight)
        context.insert(set)
        if kind == .warmup {
            // Isınma setleri her zaman çalışma setlerinden önce gelir
            let insertIndex = (se.sortedSets.lastIndex { $0.kind == .warmup } ?? -1) + 1
            var ordered = se.sortedSets
            set.exercise = se
            ordered.insert(set, at: min(insertIndex, ordered.count))
            for (i, s) in ordered.enumerated() { s.order = i }
        } else {
            set.order = se.nextOrder
            set.exercise = se
        }
        try? context.save()
        return set
    }

    func delete(_ set: SetEntry) {
        let se = set.exercise
        context.delete(set)
        if let se { for (i, s) in se.sortedSets.filter({ $0.uid != set.uid }).enumerated() { s.order = i } }
        try? context.save()
    }

    func toggleKind(_ set: SetEntry) {
        guard let se = set.exercise else { return }
        set.kind = set.kind == .warmup ? .working : .warmup
        // Isınmalar başa
        let ordered = se.sortedSets.sorted { a, b in
            if a.kind != b.kind { return a.kind == .warmup }
            return a.order < b.order
        }
        for (i, s) in ordered.enumerated() { s.order = i }
        try? context.save()
    }

    /// Seti tamamlandı olarak işaretler. Boş alanlar önceki değerle (veya hedefle) doldurulur.
    /// - Returns: Set tamamlandıysa true
    @discardableResult
    func complete(_ set: SetEntry, previous: SetEntry?) -> Bool {
        guard let se = set.exercise else { return false }
        if set.weight == nil { set.weight = previous?.weight ?? se.sortedSets.last(where: { $0.weight != nil && $0.uid != set.uid })?.weight }
        if set.reps == nil { set.reps = previous?.reps ?? (set.kind == .warmup ? nil : se.repsMin) }
        guard (set.reps ?? 0) > 0 else { return false }
        set.isCompleted = true
        set.completedAt = .now
        try? context.save()
        return true
    }

    func uncomplete(_ set: SetEntry) {
        set.isCompleted = false
        set.completedAt = nil
        try? context.save()
    }

    /// Önerilen ağırlığı henüz tamamlanmamış çalışma setlerine uygular (kullanıcı onayıyla).
    func applyWeight(_ weight: Double, to se: SessionExercise) {
        for s in se.sets where s.kind == .working && !s.isCompleted { s.weight = weight }
        try? context.save()
    }

    // MARK: Hareketler

    func addExercise(_ ex: Exercise, to session: WorkoutSession) {
        let order = (session.exercises.map(\.order).max() ?? -1) + 1
        let se = SessionExercise(order: order, exerciseId: ex.exerciseId, name: ex.name, muscleGroup: ex.muscleGroup,
                                 equipment: ex.equipment, plannedSets: 3, repsMin: 8, repsMax: 12, restSeconds: 90,
                                 targetRIR: nil, templateEntryId: nil, alternatives: [])
        context.insert(se)
        se.session = session
        createPlannedSets(for: se, warmups: 0, working: 3)
        try? context.save()
    }

    /// Hareketi alternatifiyle değiştirir. Tamamlanmış setler korunur, kalan setlerin
    /// ağırlığı yeni hareketin geçmişine göre yenilenir. Geçmiş yeni exercise_id altında tutulur.
    func replace(_ se: SessionExercise, with ex: Exercise) {
        guard ex.exerciseId != se.exerciseId else { return }
        let original = se.replacedExerciseId ?? se.exerciseId
        var alts = se.alternatives
        if !alts.contains(se.exerciseId) { alts.insert(se.exerciseId, at: 0) }
        alts.removeAll { $0 == ex.exerciseId }
        se.alternatives = alts
        se.replacedExerciseId = (original == ex.exerciseId) ? nil : original
        se.exerciseId = ex.exerciseId
        se.name = ex.name
        se.equipment = ex.equipment
        if !ex.muscleGroup.isEmpty { se.muscleGroup = ex.muscleGroup }
        let prev = HistoryService.lastPerformance(of: ex.exerciseId, context, excluding: se.session?.uid)
        let prevWorking = prev?.sortedSets.filter { $0.kind == .working && $0.isCompleted } ?? []
        let lastWeight = prevWorking.compactMap(\.weight).last
        var workingIndex = 0
        for s in se.sortedSets where !s.isCompleted {
            if s.kind == .working {
                s.weight = workingIndex < prevWorking.count ? (prevWorking[workingIndex].weight ?? lastWeight) : lastWeight
                workingIndex += 1
            } else {
                s.weight = nil
            }
            s.reps = nil
            s.rir = nil
        }
        try? context.save()
    }

    func delete(_ se: SessionExercise) {
        let session = se.session
        context.delete(se)
        if let session {
            for (i, e) in session.sortedExercises.filter({ $0.uid != se.uid }).enumerated() { e.order = i }
        }
        try? context.save()
    }

    func reorder(_ session: WorkoutSession, from source: IndexSet, to destination: Int) {
        var list = session.sortedExercises
        list.move(fromOffsets: source, toOffset: destination)
        for (i, e) in list.enumerated() { e.order = i }
        try? context.save()
    }

    func move(_ se: SessionExercise, by delta: Int) {
        guard let session = se.session else { return }
        var list = session.sortedExercises
        guard let i = list.firstIndex(where: { $0.uid == se.uid }) else { return }
        let j = i + delta
        guard j >= 0, j < list.count else { return }
        list.swapAt(i, j)
        for (k, e) in list.enumerated() { e.order = k }
        try? context.save()
    }

    // MARK: Bitirme

    /// Antrenmanı bitirir: boş ve tamamlanmamış setler silinir, rotasyon ilerler.
    func finish(_ session: WorkoutSession) {
        for se in session.exercises {
            for s in se.sets where !s.isCompleted && !s.hasData { context.delete(s) }
        }
        for se in session.exercises where se.sets.allSatisfy({ !$0.isCompleted }) && se.sets.filter({ $0.hasData }).isEmpty {
            context.delete(se)
        }
        session.endedAt = .now
        if let uid = session.programUID, let dayId = session.dayId {
            let d = FetchDescriptor<Program>()
            if let program = (try? context.fetch(d))?.first(where: { $0.uid == uid }) {
                program.lastCompletedDayId = dayId
                program.updatedAt = .now
            }
        }
        try? context.save()
    }

    func discard(_ session: WorkoutSession) {
        context.delete(session)
        try? context.save()
    }

    // MARK: Özel hareket

    func createCustomExercise(name: String, muscleGroup: String, equipment: Equipment) -> Exercise {
        let base = Self.slug(name)
        var id = base.isEmpty ? "custom_exercise" : base
        var n = 2
        while HistoryService.exercise(id, context) != nil { id = "\(base)_\(n)"; n += 1 }
        let ex = Exercise(exerciseId: id, name: name, muscleGroup: muscleGroup, equipment: equipment, isCustom: true)
        context.insert(ex)
        try? context.save()
        return ex
    }

    static func slug(_ s: String) -> String {
        let map: [Character: String] = ["ç": "c", "ğ": "g", "ı": "i", "İ": "i", "ö": "o", "ş": "s", "ü": "u"]
        var out = ""
        for ch in s.lowercased() {
            if let r = map[ch] { out += r }
            else if ch.isASCII && (ch.isLetter || ch.isNumber) { out.append(ch) }
            else if !out.hasSuffix("_") { out += "_" }
        }
        return out.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }
}

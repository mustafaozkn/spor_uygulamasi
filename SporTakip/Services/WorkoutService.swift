import Foundation
import SwiftData
import SwiftUI

/// Set tamamlama sonucu. Eksik veri varsa set tamamlanmaz; değer asla kullanıcı yerine uydurulmaz.
enum SetCompletionResult: Equatable {
    case completed
    case needsReps
    case needsBothSides
    case needsWeight
    case needsDuration

    var message: String {
        switch self {
        case .completed: return ""
        case .needsReps: return "Önce tekrar sayısını gir."
        case .needsBothSides: return "Önce sol ve sağ tekrarları gir."
        case .needsWeight: return "Önce ağırlığı gir."
        case .needsDuration: return "Önce süreyi gir ya da seti başlat."
        }
    }
}

/// Antrenman oturumu işlemleri (başlatma, set ekleme, değiştirme, bitirme).
struct WorkoutService {
    let context: ModelContext

    // MARK: Başlatma

    func start(day: WorkoutDay) -> WorkoutSession {
        let program = day.program
        let session = WorkoutSession(programUID: program?.uid, programId: program?.programId,
                                     programName: program?.name ?? "", programVersion: day.version?.versionNumber,
                                     dayId: day.dayId, dayName: day.name)
        session.category = program?.category ?? ProgramCategory.gym.rawValue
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
            se.trackingRaw = te.trackingRaw
            se.perSide = te.perSide
            se.durationMin = te.durationMin
            se.durationMax = te.durationMax
            se.targetWeight = te.targetWeight
            applyProfile(of: ex, to: se)
            se.session = session
            createPlannedSets(for: se, warmups: te.warmupSets, working: te.sets)
        }
        Persistence.save(context)
        return session
    }

    func startEmpty() -> WorkoutSession {
        let session = WorkoutSession(programUID: nil, programId: nil, programName: "", programVersion: nil,
                                     dayId: nil, dayName: "Serbest antrenman")
        context.insert(session)
        Persistence.save(context)
        return session
    }

    /// Hareketin ekipman profilini (yükleme modu, koltuk ayarı) antrenman kaydına kopyalar.
    private func applyProfile(of ex: Exercise?, to se: SessionExercise) {
        se.loadModeRaw = ex?.loadModeRaw ?? LoadMode.total.rawValue
        se.equipmentSnapshot = ex?.equipmentSnapshot ?? ""
    }

    /// Planlanan setleri oluşturur. Çalışma setlerinin ağırlığı hareketin son kullanılan
    /// ağırlığıyla (geçmiş yoksa programdaki hedef ağırlıkla) önceden doldurulur. Tekrar/süre
    /// alanları boş kalır; ağırlık artışı otomatik uygulanmaz.
    private func createPlannedSets(for se: SessionExercise, warmups: Int, working: Int) {
        let weights = startWeights(for: se, count: max(1, working))
        var order = 0
        for _ in 0..<max(0, warmups) {
            let s = SetEntry(order: order, kind: .warmup)
            context.insert(s); s.exercise = se
            order += 1
        }
        for i in 0..<max(1, working) {
            let s = SetEntry(order: order, kind: .working, weight: weights[i])
            context.insert(s); s.exercise = se
            order += 1
        }
    }

    /// Her çalışma seti için başlangıç ağırlığı: önceki antrenmanın aynı sıradaki seti,
    /// yoksa son kullanılan ağırlık, hiç geçmiş yoksa programdaki hedef ağırlık.
    private func startWeights(for se: SessionExercise, count: Int) -> [Double?] {
        let previous = HistoryService.lastPerformance(of: se.exerciseId, context, excluding: se.session?.uid)
        let prevWorking = previous?.sortedSets.filter { $0.kind == .working && $0.isCompleted } ?? []
        let lastWeight = prevWorking.isEmpty ? se.targetWeight : prevWorking.compactMap(\.weight).last
        return (0..<count).map { i in i < prevWorking.count ? (prevWorking[i].weight ?? lastWeight) : lastWeight }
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
        Persistence.save(context)
        return set
    }

    func delete(_ set: SetEntry) {
        let se = set.exercise
        context.delete(set)
        if let se { for (i, s) in se.sortedSets.filter({ $0.uid != set.uid }).enumerated() { s.order = i } }
        Persistence.save(context)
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
        Persistence.save(context)
    }

    /// Seti başlatır (isteğe bağlı özellik). Gerçek set süresi ve dinlenme bu andan ölçülür.
    func startSet(_ set: SetEntry, at date: Date = .now) {
        guard !set.isCompleted else { return }
        set.startedAt = date
        Persistence.save(context, "Set başlangıcı")
    }

    func cancelStart(_ set: SetEntry) {
        set.startedAt = nil
        Persistence.save(context, "Set başlangıcı")
    }

    /// Seti tamamlar. Kullanıcının girmediği tekrar/ağırlık değerleri DOLDURULMAZ: eksik varsa
    /// set tamamlanmaz ve neyin eksik olduğu döner. Süre bazlı sette, set başlatıldıysa ve süre
    /// girilmediyse ölçülen süre yazılır (bu gerçek bir ölçümdür).
    @discardableResult
    func complete(_ set: SetEntry, at date: Date = .now) -> SetCompletionResult {
        guard let se = set.exercise else { return .needsReps }
        switch se.tracking {
        case .time:
            if (set.durationSeconds ?? 0) <= 0, let start = set.startedAt {
                let elapsed = Int(date.timeIntervalSince(start).rounded())
                if elapsed > 0 { set.durationSeconds = elapsed }
            }
            guard (set.durationSeconds ?? 0) > 0 else { return .needsDuration }
        case .reps:
            if se.perSide {
                guard let l = set.repsLeft, let r = set.repsRight, l > 0, r > 0 else { return .needsBothSides }
                // İlerleme hesabında zayıf taraf esas alınır
                set.reps = min(l, r)
            } else {
                guard (set.reps ?? 0) > 0 else { return .needsReps }
            }
            if Self.requiresWeight(se.equipment) && set.kind == .working && set.weight == nil { return .needsWeight }
        }
        set.isCompleted = true
        set.completedAt = date
        Persistence.save(context, "Set")
        return .completed
    }

    static func requiresWeight(_ eq: Equipment) -> Bool {
        eq.countsTowardVolume && eq != .other
    }

    func uncomplete(_ set: SetEntry) {
        set.isCompleted = false
        set.completedAt = nil
        Persistence.save(context)
    }

    /// Önerilen ağırlığı henüz tamamlanmamış çalışma setlerine uygular (kullanıcı onayıyla).
    func applyWeight(_ weight: Double, to se: SessionExercise) {
        for s in se.sets where s.kind == .working && !s.isCompleted { s.weight = weight }
        Persistence.save(context)
    }

    // MARK: Hareketler

    func addExercise(_ ex: Exercise, to session: WorkoutSession) {
        let order = (session.exercises.map(\.order).max() ?? -1) + 1
        let se = SessionExercise(order: order, exerciseId: ex.exerciseId, name: ex.name, muscleGroup: ex.muscleGroup,
                                 equipment: ex.equipment, plannedSets: 3, repsMin: 8, repsMax: 12, restSeconds: 90,
                                 targetRIR: nil, templateEntryId: nil, alternatives: [])
        context.insert(se)
        applyProfile(of: ex, to: se)
        se.session = session
        createPlannedSets(for: se, warmups: 0, working: 3)
        Persistence.save(context)
    }

    /// Hareketi alternatifiyle değiştirir.
    /// - Tamamlanmış set yoksa kayıt yerinde değiştirilir.
    /// - Tamamlanmış set varsa kayıt bölünür: tamamlanan setler eski exercise_id altında (eski
    ///   hareketin geçmişinde) kalır, kalan setler yeni exercise_id ile hemen sonraki yeni kayda
    ///   geçer. Planlanan set sayısı ikisine paylaştırılır.
    /// - Returns: Alternatif hareketin kaydı
    @discardableResult
    func replace(_ se: SessionExercise, with ex: Exercise) -> SessionExercise {
        guard ex.exerciseId != se.exerciseId else { return se }
        var alts = se.alternatives
        if !alts.contains(se.exerciseId) { alts.insert(se.exerciseId, at: 0) }
        alts.removeAll { $0 == ex.exerciseId }
        let original = se.replacedExerciseId ?? se.exerciseId

        let completed = se.sets.filter(\.isCompleted)
        guard !completed.isEmpty, let session = se.session else {
            // Yerinde değiştir (henüz set yapılmadı)
            se.alternatives = alts
            se.replacedExerciseId = (original == ex.exerciseId) ? nil : original
            se.exerciseId = ex.exerciseId
            se.name = ex.name
            se.equipment = ex.equipment
            se.targetWeight = nil
            if !ex.muscleGroup.isEmpty { se.muscleGroup = ex.muscleGroup }
            applyProfile(of: ex, to: se)
            let working = se.sortedSets.filter { $0.kind == .working }
            let weights = startWeights(for: se, count: max(1, working.count))
            for (i, s) in working.enumerated() { s.weight = weights[min(i, weights.count - 1)] }
            for s in se.sets {
                if s.kind == .warmup { s.weight = nil }
                s.reps = nil; s.rir = nil; s.durationSeconds = nil
                s.repsLeft = nil; s.repsRight = nil; s.startedAt = nil
            }
            Persistence.save(context, "Hareket değişikliği")
            return se
        }

        // Böl: tamamlanan setler eski harekette kalır, tamamlanmayanlar silinir
        let completedWorking = completed.filter { $0.kind == .working }.count
        let pendingWorking = se.sets.filter { !$0.isCompleted && $0.kind == .working }.count
        let remainingPlanned = max(0, se.plannedSets - completedWorking)
        for s in se.sets where !s.isCompleted { context.delete(s) }
        se.plannedSets = min(se.plannedSets, completedWorking)

        for other in session.exercises where other.uid != se.uid && other.order > se.order { other.order += 1 }
        let newSE = SessionExercise(order: se.order + 1, exerciseId: ex.exerciseId, name: ex.name,
                                    muscleGroup: ex.muscleGroup.isEmpty ? se.muscleGroup : ex.muscleGroup,
                                    equipment: ex.equipment, plannedSets: remainingPlanned, repsMin: se.repsMin,
                                    repsMax: se.repsMax, restSeconds: se.restSeconds, targetRIR: se.targetRIR,
                                    templateEntryId: se.templateEntryId, alternatives: alts,
                                    replacedExerciseId: original, notes: se.notes)
        context.insert(newSE)
        newSE.trackingRaw = se.trackingRaw
        newSE.perSide = se.perSide
        newSE.durationMin = se.durationMin
        newSE.durationMax = se.durationMax
        applyProfile(of: ex, to: newSE)
        newSE.session = session
        createPlannedSets(for: newSE, warmups: 0, working: max(1, pendingWorking))
        Persistence.save(context, "Hareket değişikliği")
        return newSE
    }

    func delete(_ se: SessionExercise) {
        let session = se.session
        context.delete(se)
        if let session {
            for (i, e) in session.sortedExercises.filter({ $0.uid != se.uid }).enumerated() { e.order = i }
        }
        Persistence.save(context)
    }

    func reorder(_ session: WorkoutSession, from source: IndexSet, to destination: Int) {
        var list = session.sortedExercises
        list.move(fromOffsets: source, toOffset: destination)
        for (i, e) in list.enumerated() { e.order = i }
        Persistence.save(context)
    }

    func move(_ se: SessionExercise, by delta: Int) {
        guard let session = se.session else { return }
        var list = session.sortedExercises
        guard let i = list.firstIndex(where: { $0.uid == se.uid }) else { return }
        let j = i + delta
        guard j >= 0, j < list.count else { return }
        list.swapAt(i, j)
        for (k, e) in list.enumerated() { e.order = k }
        Persistence.save(context)
    }

    // MARK: Bitirme

    /// Set kullanıcı tarafından hiç doldurulmadı mı (yalnızca önceden doldurulmuş ağırlık olabilir)
    static func isUntouched(_ s: SetEntry) -> Bool {
        !s.isCompleted && s.reps == nil && s.rir == nil && s.durationSeconds == nil && s.repsLeft == nil && s.repsRight == nil
    }

    /// Antrenmanı bitirir: kullanıcının dokunmadığı tamamlanmamış setler silinir (plan
    /// karşılaştırmasında "atlanan set" olarak görünürler). Programdan gelmeyen ve hiç
    /// yapılmayan hareketler kaldırılır. Rotasyon yalnızca antrenmanın kendi programında ilerler;
    /// ev rutinleri ana programı etkilemez.
    func finish(_ session: WorkoutSession, at date: Date = .now) {
        for se in session.exercises {
            let untouched = se.sets.allSatisfy(Self.isUntouched)
            if untouched && se.plannedSetsForAdherence == 0 {
                context.delete(se)
                continue
            }
            for s in se.sets where Self.isUntouched(s) { context.delete(s) }
        }
        session.endedAt = date
        if let uid = session.programUID, let dayId = session.dayId {
            let d = FetchDescriptor<Program>()
            if let program = (try? context.fetch(d))?.first(where: { $0.uid == uid }) {
                program.lastCompletedDayId = dayId
                program.updatedAt = .now
            }
        }
        Persistence.save(context, "Antrenman")
        // Günlük aktivite: antrenmandan tahmini enerji kaydı (elle düzeltilmiş kcal korunur)
        ActivityService(context: context).syncWorkout(session)
    }

    func discard(_ session: WorkoutSession) {
        context.delete(session)
        Persistence.save(context)
    }

    // MARK: Özel hareket

    func createCustomExercise(name: String, muscleGroup: String, equipment: Equipment) -> Exercise {
        let base = Self.slug(name)
        var id = base.isEmpty ? "custom_exercise" : base
        var n = 2
        while HistoryService.exercise(id, context) != nil { id = "\(base)_\(n)"; n += 1 }
        let ex = Exercise(exerciseId: id, name: name, muscleGroup: muscleGroup, equipment: equipment, isCustom: true)
        context.insert(ex)
        Persistence.save(context)
        return ex
    }

    /// Kütüphanedeki hareketi kullanıcının hareketlerine ekler (zaten varsa mevcut kaydı döndürür).
    func exercise(fromCatalog e: CatalogExercise) -> Exercise {
        if let existing = HistoryService.exercise(e.id, context) { return existing }
        let ex = Exercise(exerciseId: e.id, name: e.nameEN, muscleGroup: e.muscleGroup,
                          secondaryMuscles: e.secondaryMuscles, equipment: e.equipment)
        context.insert(ex)
        Persistence.save(context)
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

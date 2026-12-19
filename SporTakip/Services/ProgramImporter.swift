import Foundation
import SwiftData

enum ImportMode: Hashable {
    /// Yeni program olarak kaydet
    case createNew
    /// Var olan programın yeni versiyonu olarak kaydet (eski versiyon arşivlenir)
    case update(programUID: UUID)
}

/// Import ön izlemesinde her hareket için geçmişle ilişki bilgisi.
struct ExerciseLinkInfo: Identifiable {
    enum Status { case new, linked(previousName: String, sessions: Int), nameCollision(existingId: String, existingName: String) }
    var id: String { definition.exerciseId }
    var definition: DraftExerciseDefinition
    var status: Status
}

enum ImportError: LocalizedError {
    case programNotFound
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .programNotFound: return "Güncellenecek program bulunamadı."
        case .saveFailed(let m): return "Kaydedilemedi, mevcut verileriniz değiştirilmedi. (\(m))"
        }
    }
}
struct ProgramImporter {
    let context: ModelContext

    func programs() -> [Program] {
        let d = FetchDescriptor<Program>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        return (try? context.fetch(d)) ?? []
    }

    /// Ana (spor salonu) programlar. Ev rutinleri aktif program/rotasyon seçiminde yer almaz.
    func gymPrograms() -> [Program] { programs().filter { !$0.isHomeRoutine } }

    static func activeProgram(_ ctx: ModelContext) -> Program? {
        let d = FetchDescriptor<Program>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        return ((try? ctx.fetch(d)) ?? []).first { $0.isActive && !$0.isHomeRoutine }
    }

    func program(withProgramId id: String) -> Program? {
        programs().first { $0.programId == id }
    }

    func program(uid: UUID) -> Program? {
        programs().first { $0.uid == uid }
    }

    /// Hareketlerin mevcut geçmişle nasıl eşleşeceğini hesaplar. Eşleştirme yalnızca
    /// exercise_id ile yapılır; isim benzerliği sadece uyarı olarak gösterilir.
    func linkInfo(for draft: ProgramDraft) -> [ExerciseLinkInfo] {
        let all = HistoryService.allExercises(context)
        let byId = Dictionary(all.map { ($0.exerciseId, $0) }, uniquingKeysWith: { a, _ in a })
        return draft.exerciseDefinitions.map { def in
            if let ex = byId[def.exerciseId] {
                return ExerciseLinkInfo(definition: def, status: .linked(previousName: ex.name,
                                                                          sessions: HistoryService.sessionCount(for: def.exerciseId, context)))
            }
            let normalized = Self.normalize(def.name)
            if let same = all.first(where: { Self.normalize($0.name) == normalized }) {
                return ExerciseLinkInfo(definition: def, status: .nameCollision(existingId: same.exerciseId, existingName: same.name))
            }
            return ExerciseLinkInfo(definition: def, status: .new)
        }
    }

    static func normalize(_ s: String) -> String {
        s.lowercased().folding(options: [.diacriticInsensitive], locale: Locale(identifier: "tr_TR"))
            .filter { $0.isLetter || $0.isNumber }
    }

    /// Programı kaydeder. Her şey tek seferde kaydedilir; hata olursa hiçbir değişiklik kalmaz.
    @discardableResult
    func apply(draft: ProgramDraft, sourceJSON: String, mode: ImportMode, activate: Bool) throws -> Program {
        do {
            let program = try applyUnsaved(draft: draft, sourceJSON: sourceJSON, mode: mode, activate: activate)
            try context.save()
            return program
        } catch {
            context.rollback()
            if let e = error as? ImportError { throw e }
            throw ImportError.saveFailed(error.localizedDescription)
        }
    }

    private func applyUnsaved(draft: ProgramDraft, sourceJSON: String, mode: ImportMode, activate: Bool) throws -> Program {
        // 1) Hareket kataloğu: exercise_id ile eşleştir, yoksa oluştur
        for def in draft.exerciseDefinitions {
            if let ex = HistoryService.exercise(def.exerciseId, context) {
                if def.nameExplicit { ex.name = def.name }
                if !def.muscleGroup.isEmpty { ex.muscleGroup = def.muscleGroup }
                if !def.secondaryMuscles.isEmpty { ex.secondaryMuscles = def.secondaryMuscles }
                if def.equipmentExplicit || ex.equipment == .other { ex.equipment = def.equipment }
            } else {
                context.insert(Exercise(exerciseId: def.exerciseId, name: def.name, muscleGroup: def.muscleGroup,
                                        secondaryMuscles: def.secondaryMuscles, equipment: def.equipment))
            }
        }

        // 2) Program
        let program: Program
        switch mode {
        case .createNew:
            var pid = draft.programId
            var n = 2
            let existingIds = Set(programs().map(\.programId))
            while existingIds.contains(pid) { pid = "\(draft.programId)_\(n)"; n += 1 }
            program = Program(programId: pid, name: draft.name, summary: draft.description, weightUnit: draft.weightUnit,
                              daysMin: draft.daysPerWeekMin, daysMax: draft.daysPerWeekMax)
            program.category = draft.category
            program.routineType = draft.routineType
            context.insert(program)
        case .update(let uid):
            guard let p = self.program(uid: uid) else { throw ImportError.programNotFound }
            program = p
            program.name = draft.name
            program.summary = draft.description
            program.weightUnit = draft.weightUnit
            program.daysMin = draft.daysPerWeekMin
            program.daysMax = draft.daysPerWeekMax
            program.category = draft.category
            program.routineType = draft.routineType
            program.isArchived = false
            for v in program.versions { v.isCurrent = false }
        }

        // 3) Yeni versiyon (eski versiyonlar silinmez, arşivde kalır)
        let nextNumber = (program.versions.map(\.versionNumber).max() ?? 0) + 1
        let version = ProgramVersion(versionNumber: nextNumber, declaredVersion: draft.programVersion,
                                     isCurrent: true, sourceJSON: sourceJSON)
        context.insert(version)
        version.program = program

        for (i, w) in draft.workouts.enumerated() {
            let day = WorkoutDay(dayId: w.id, name: w.name, order: i, notes: w.notes)
            context.insert(day)
            day.version = version
            for (j, e) in w.exercises.enumerated() {
                let te = TemplateExercise(entryId: e.entryId, exerciseId: e.exerciseId, name: e.name, order: j, sets: e.sets,
                                          warmupSets: e.warmupSets, repsMin: e.repsMin, repsMax: e.repsMax,
                                          restSeconds: e.restSeconds, targetRIR: e.targetRIR, muscleGroup: e.muscleGroup,
                                          alternatives: e.alternatives, notes: e.notes)
                te.trackingRaw = e.tracking.rawValue
                te.perSide = e.perSide
                te.durationMin = e.durationMin
                te.durationMax = e.durationMax
                te.targetWeight = e.targetWeight
                context.insert(te)
                te.day = day
            }
        }

        // 4) Rotasyon: son tamamlanan gün yeni versiyonda yoksa sıra baştan başlar (Rotation bunu ele alır)
        // 5) Aktif program yalnızca spor salonu programları arasında seçilir; ev rutini
        //    import edilirken ana programın aktifliği ve rotasyonu değişmez.
        program.updatedAt = .now
        if program.isHomeRoutine {
            program.isActive = false
        } else if activate || gymPrograms().filter({ $0.isActive }).isEmpty {
            for p in gymPrograms() where p.uid != program.uid { p.isActive = false }
            program.isActive = true
        }
        return program
    }

    func setActive(_ program: Program) {
        guard !program.isHomeRoutine else { return }
        for p in gymPrograms() { p.isActive = (p.uid == program.uid) }
        program.isArchived = false
        Persistence.save(context)
    }
}

/// Veritabanındaki program versiyonunu şemaya uygun JSON'a çevirir.
enum ProgramExporter {
    static func draft(for version: ProgramVersion, context: ModelContext) -> ProgramDraft? {
        guard let program = version.program else { return nil }
        var defs: [DraftExerciseDefinition] = []
        var seen = Set<String>()
        func addDef(_ id: String, fallbackName: String, muscle: String) {
            guard !seen.contains(id) else { return }
            seen.insert(id)
            let ex = HistoryService.exercise(id, context)
            defs.append(DraftExerciseDefinition(exerciseId: id, name: ex?.name ?? fallbackName,
                                                muscleGroup: ex?.muscleGroup.isEmpty == false ? ex!.muscleGroup : muscle,
                                                secondaryMuscles: ex?.secondaryMuscles ?? [],
                                                equipment: ex?.equipment ?? Equipment.infer(fromExerciseId: id),
                                                equipmentExplicit: true, nameExplicit: true))
        }
        let workouts: [DraftWorkout] = version.sortedDays.map { day in
            DraftWorkout(id: day.dayId, name: day.name, notes: day.notes, exercises: day.sortedExercises.map { te in
                let ex = HistoryService.exercise(te.exerciseId, context)
                addDef(te.exerciseId, fallbackName: te.name, muscle: te.muscleGroup)
                return DraftExercise(entryId: te.entryId, exerciseId: te.exerciseId, name: te.name, sets: te.sets,
                                     warmupSets: te.warmupSets, repsMin: te.repsMin, repsMax: te.repsMax,
                                     restSeconds: te.restSeconds, targetRIR: te.targetRIR, muscleGroup: te.muscleGroup,
                                     secondaryMuscles: ex?.secondaryMuscles ?? [],
                                     equipment: ex?.equipment ?? Equipment.infer(fromExerciseId: te.exerciseId),
                                     alternatives: te.alternatives, notes: te.notes,
                                     tracking: te.tracking, perSide: te.perSide, durationMin: te.durationMin,
                                     durationMax: te.durationMax, targetWeight: te.targetWeight)
            })
        }
        for day in version.sortedDays {
            for te in day.sortedExercises {
                for alt in te.alternatives { addDef(alt, fallbackName: ProgramExporter.humanize(alt), muscle: te.muscleGroup) }
            }
        }
        return ProgramDraft(schemaVersion: ProgramSchema.currentVersion, programId: program.programId,
                            programVersion: version.declaredVersion, name: program.name, description: program.summary,
                            daysPerWeekMin: program.daysMin, daysPerWeekMax: program.daysMax, rotation: "sequential",
                            weightUnit: program.weightUnit, workouts: workouts, exerciseDefinitions: defs,
                            category: program.category, routineType: program.routineType)
    }

    static func json(for version: ProgramVersion, context: ModelContext) -> String {
        guard let d = draft(for: version, context: context), let s = try? ProgramDocument(draft: d).jsonString() else {
            return version.sourceJSON
        }
        return s
    }

    static func humanize(_ id: String) -> String {
        id.split(whereSeparator: { $0 == "_" || $0 == "-" }).map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }
}

import Foundation
import SwiftData

/// Tam yedek alma ve geri yükleme.
struct BackupService {
    let context: ModelContext

    // MARK: Yedek alma

    func makeBackup() throws -> Data {
        let exercises = ((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).map {
            BackupFile.ExerciseDTO(exerciseId: $0.exerciseId, name: $0.name, muscleGroup: $0.muscleGroup,
                                   secondaryMuscles: $0.secondaryMuscles, equipment: $0.equipmentRaw, notes: $0.notes,
                                   isCustom: $0.isCustom, createdAt: $0.createdAt,
                                   incrementOverride: $0.incrementOverride, availableWeights: $0.availableWeights,
                                   seatSettings: $0.seatSettings, loadMode: $0.loadModeRaw, formNotes: $0.formNotes)
        }
        let programs = ((try? context.fetch(FetchDescriptor<Program>())) ?? []).map { p in
            BackupFile.ProgramDTO(uid: p.uid, programId: p.programId, name: p.name, summary: p.summary, weightUnit: p.weightUnit,
                                  daysMin: p.daysMin, daysMax: p.daysMax, isActive: p.isActive, isArchived: p.isArchived,
                                  lastCompletedDayId: p.lastCompletedDayId, createdAt: p.createdAt, updatedAt: p.updatedAt,
                                  versions: p.versions.sorted { $0.versionNumber < $1.versionNumber }.map { v in
                BackupFile.VersionDTO(uid: v.uid, versionNumber: v.versionNumber, declaredVersion: v.declaredVersion,
                                      importedAt: v.importedAt, isCurrent: v.isCurrent, sourceJSON: v.sourceJSON,
                                      days: v.sortedDays.map { d in
                    BackupFile.DayDTO(dayId: d.dayId, name: d.name, order: d.order, notes: d.notes,
                                      exercises: d.sortedExercises.map { t in
                        BackupFile.TemplateExerciseDTO(uid: t.uid, entryId: t.entryId, exerciseId: t.exerciseId, name: t.name,
                                                       order: t.order, sets: t.sets, warmupSets: t.warmupSets, repsMin: t.repsMin,
                                                       repsMax: t.repsMax, restSeconds: t.restSeconds, targetRIR: t.targetRIR,
                                                       muscleGroup: t.muscleGroup, alternatives: t.alternatives, notes: t.notes,
                                                       tracking: t.trackingRaw, perSide: t.perSide, durationMin: t.durationMin,
                                                       durationMax: t.durationMax, targetWeight: t.targetWeight)
                    })
                })
            }, category: p.category, routineType: p.routineType)
        }
        let sessions = HistoryService.allSessions(context).map { s in
            BackupFile.SessionDTO(uid: s.uid, programUID: s.programUID, programId: s.programId, programName: s.programName,
                                  programVersion: s.programVersion, dayId: s.dayId, dayName: s.dayName,
                                  startedAt: s.startedAt, endedAt: s.endedAt, notes: s.notes,
                                  exercises: s.sortedExercises.map { e in
                BackupFile.SessionExerciseDTO(uid: e.uid, order: e.order, exerciseId: e.exerciseId, name: e.name,
                                              muscleGroup: e.muscleGroup, equipment: e.equipmentRaw, plannedSets: e.plannedSets,
                                              repsMin: e.repsMin, repsMax: e.repsMax, restSeconds: e.restSeconds,
                                              targetRIR: e.targetRIR, templateEntryId: e.templateEntryId,
                                              alternatives: e.alternatives, replacedExerciseId: e.replacedExerciseId,
                                              notes: e.notes, sets: e.sortedSets.map { st in
                    BackupFile.SetDTO(uid: st.uid, order: st.order, kind: st.kindRaw, weight: st.weight, reps: st.reps,
                                      rir: st.rir, isCompleted: st.isCompleted, completedAt: st.completedAt,
                                      startedAt: st.startedAt, durationSeconds: st.durationSeconds,
                                      repsLeft: st.repsLeft, repsRight: st.repsRight)
                }, tracking: e.trackingRaw, perSide: e.perSide, durationMin: e.durationMin, durationMax: e.durationMax,
                   targetWeight: e.targetWeight, loadMode: e.loadModeRaw, equipmentSnapshot: e.equipmentSnapshot)
            }, category: s.category)
        }
        let measurements = ((try? context.fetch(FetchDescriptor<BodyMeasurement>())) ?? []).map {
            BackupFile.MeasurementDTO(uid: $0.uid, date: $0.date, bodyWeight: $0.bodyWeight, waist: $0.waist, note: $0.note)
        }
        let file = BackupFile(exportedAt: .now, exercises: exercises, programs: programs, sessions: sessions, measurements: measurements)
        return try BackupFile.encoder().encode(file)
    }

    static func fileName(date: Date = .now) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd_HHmm"
        return "SporTakip_yedek_\(f.string(from: date)).json"
    }

    // MARK: Geri yükleme

    struct RestoreSummary {
        var exercises: Int, programs: Int, sessions: Int, measurements: Int
    }

    /// Mevcut veriyi yedektekiyle değiştirir. İşlemden önce mevcut verinin bir güvenlik
    /// kopyası alınır (Belgeler klasörüne de yazılır); geri yükleme herhangi bir adımda
    /// başarısız olursa bu kopya otomatik olarak geri yüklenir, yani veri kaybolmaz.
    func restore(_ file: BackupFile) throws -> RestoreSummary {
        let safetyData = try makeBackup()
        let safetyURL = URL.documentsDirectory.appending(path: "geri_yukleme_oncesi_otomatik_yedek.json")
        try? safetyData.write(to: safetyURL, options: .atomic)
        do {
            return try replaceAll(with: file)
        } catch {
            if let safety = try? BackupFile.decode(safetyData) { _ = try? replaceAll(with: safety) }
            throw error
        }
    }

    private func replaceAll(with file: BackupFile) throws -> RestoreSummary {
        do {
            // Toplu silme (delete(model:)) ilişkilerde kısıt hatası verdiği için nesne
            // bazında siliyoruz; alt kayıtlar cascade kuralıyla birlikte silinir.
            for s in try context.fetch(FetchDescriptor<WorkoutSession>()) { context.delete(s) }
            for p in try context.fetch(FetchDescriptor<Program>()) { context.delete(p) }
            for e in try context.fetch(FetchDescriptor<Exercise>()) { context.delete(e) }
            for m in try context.fetch(FetchDescriptor<BodyMeasurement>()) { context.delete(m) }
            // Silmeler kaydedilmeden yeni kayıtlar eklenirse unique alanlar çakışabilir
            try context.save()
        } catch {
            context.rollback()
            throw error
        }

        do {
            for e in file.exercises {
                let ex = Exercise(exerciseId: e.exerciseId, name: e.name, muscleGroup: e.muscleGroup,
                                  secondaryMuscles: e.secondaryMuscles, equipment: Equipment(rawValue: e.equipment) ?? .other,
                                  notes: e.notes, isCustom: e.isCustom, createdAt: e.createdAt)
                ex.incrementOverride = e.incrementOverride
                ex.availableWeights = e.availableWeights ?? []
                ex.seatSettings = e.seatSettings ?? ""
                ex.loadModeRaw = e.loadMode ?? LoadMode.total.rawValue
                ex.formNotes = e.formNotes ?? ""
                context.insert(ex)
            }
            for p in file.programs {
                let program = Program(uid: p.uid, programId: p.programId, name: p.name, summary: p.summary, weightUnit: p.weightUnit,
                                      daysMin: p.daysMin, daysMax: p.daysMax, isActive: p.isActive, isArchived: p.isArchived,
                                      lastCompletedDayId: p.lastCompletedDayId, createdAt: p.createdAt, updatedAt: p.updatedAt)
                program.category = p.category ?? ProgramCategory.gym.rawValue
                program.routineType = p.routineType ?? ""
                context.insert(program)
                for v in p.versions {
                    let version = ProgramVersion(uid: v.uid, versionNumber: v.versionNumber, declaredVersion: v.declaredVersion,
                                                 importedAt: v.importedAt, isCurrent: v.isCurrent, sourceJSON: v.sourceJSON)
                    context.insert(version)
                    version.program = program
                    for d in v.days {
                        let day = WorkoutDay(dayId: d.dayId, name: d.name, order: d.order, notes: d.notes)
                        context.insert(day)
                        day.version = version
                        for t in d.exercises {
                            let te = TemplateExercise(uid: t.uid, entryId: t.entryId, exerciseId: t.exerciseId, name: t.name,
                                                      order: t.order, sets: t.sets, warmupSets: t.warmupSets, repsMin: t.repsMin,
                                                      repsMax: t.repsMax, restSeconds: t.restSeconds, targetRIR: t.targetRIR,
                                                      muscleGroup: t.muscleGroup, alternatives: t.alternatives, notes: t.notes)
                            te.trackingRaw = t.tracking ?? TrackingType.reps.rawValue
                            te.perSide = t.perSide ?? false
                            te.durationMin = t.durationMin
                            te.durationMax = t.durationMax
                            te.targetWeight = t.targetWeight
                            context.insert(te)
                            te.day = day
                        }
                    }
                }
            }
            for s in file.sessions {
                let session = WorkoutSession(uid: s.uid, programUID: s.programUID, programId: s.programId, programName: s.programName,
                                             programVersion: s.programVersion, dayId: s.dayId, dayName: s.dayName,
                                             startedAt: s.startedAt, endedAt: s.endedAt, notes: s.notes)
                session.category = s.category ?? ProgramCategory.gym.rawValue
                context.insert(session)
                for e in s.exercises {
                    let se = SessionExercise(uid: e.uid, order: e.order, exerciseId: e.exerciseId, name: e.name,
                                             muscleGroup: e.muscleGroup, equipment: Equipment(rawValue: e.equipment) ?? .other,
                                             plannedSets: e.plannedSets, repsMin: e.repsMin, repsMax: e.repsMax,
                                             restSeconds: e.restSeconds, targetRIR: e.targetRIR, templateEntryId: e.templateEntryId,
                                             alternatives: e.alternatives, replacedExerciseId: e.replacedExerciseId, notes: e.notes)
                    se.trackingRaw = e.tracking ?? TrackingType.reps.rawValue
                    se.perSide = e.perSide ?? false
                    se.durationMin = e.durationMin
                    se.durationMax = e.durationMax
                    se.targetWeight = e.targetWeight
                    se.loadModeRaw = e.loadMode ?? LoadMode.total.rawValue
                    se.equipmentSnapshot = e.equipmentSnapshot ?? ""
                    context.insert(se)
                    se.session = session
                    for st in e.sets {
                        let set = SetEntry(uid: st.uid, order: st.order, kind: SetKind(rawValue: st.kind) ?? .working,
                                           weight: st.weight, reps: st.reps, rir: st.rir,
                                           isCompleted: st.isCompleted, completedAt: st.completedAt)
                        set.startedAt = st.startedAt
                        set.durationSeconds = st.durationSeconds
                        set.repsLeft = st.repsLeft
                        set.repsRight = st.repsRight
                        context.insert(set)
                        set.exercise = se
                    }
                }
            }
            for m in file.measurements {
                context.insert(BodyMeasurement(uid: m.uid, date: m.date, bodyWeight: m.bodyWeight, waist: m.waist, note: m.note))
            }
            try context.save()
        } catch {
            // Eklemeler başarısız olursa: geri al ve kullanıcıya bildir.
            context.rollback()
            throw error
        }
        return RestoreSummary(exercises: file.exercises.count, programs: file.programs.count,
                              sessions: file.sessions.count, measurements: file.measurements.count)
    }
}

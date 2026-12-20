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
                                   seatSettings: $0.seatSettings, loadMode: $0.loadModeRaw, formNotes: $0.formNotes,
                                   imageBase64: $0.imageData?.base64EncodedString())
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
        // v3: yalnızca kullanıcının girdiği aktivite verileri. Apple Health önbelleği (DailyActivity) yedeğe yazılmaz.
        let profile = ((try? context.fetch(FetchDescriptor<UserProfile>())) ?? []).first.map { p in
            BackupFile.ProfileDTO(age: p.age, sex: p.sexRaw, heightCm: p.heightCm, weightKg: p.weightKg, waistCm: p.waistCm,
                                  activityLevel: p.activityLevelRaw, occupation: p.occupationRaw, goal: p.goalRaw,
                                  trainingDaysText: p.trainingDaysText, calorieAdjustment: p.calorieAdjustment,
                                  adjustmentUpdatedAt: p.adjustmentUpdatedAt, healthKitEnabled: p.healthKitEnabled,
                                  favoriteKinds: p.favoriteKinds.map(\.rawValue))
        }
        let steps = ((try? context.fetch(FetchDescriptor<ManualStepEntry>(sortBy: [SortDescriptor(\.date)]))) ?? []).map {
            BackupFile.ManualStepDTO(uid: $0.uid, date: $0.date, steps: $0.steps, source: $0.sourceRaw, minutes: $0.minutes, note: $0.note,
                                     category: $0.categoryRaw, startTime: $0.startTime)
        }
        let activities = ((try? context.fetch(FetchDescriptor<ManualActivity>(sortBy: [SortDescriptor(\.date)]))) ?? []).map {
            BackupFile.ActivityDTO(uid: $0.uid, date: $0.date, startTime: $0.startTime, minutes: $0.minutes, kind: $0.kindRaw,
                                   intensity: $0.intensityRaw, kcalOverride: $0.kcalOverride, deviceWorn: $0.deviceWorn,
                                   isPlanned: $0.isPlanned, note: $0.note, source: $0.sourceRaw, sessionUID: $0.sessionUID,
                                   estimatedKcal: $0.estimatedKcal, estimateNote: $0.estimateNote)
        }
        let file = BackupFile(exportedAt: .now, exercises: exercises, programs: programs, sessions: sessions, measurements: measurements,
                              profile: profile, manualSteps: steps, activities: activities)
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
        var activities: Int = 0
        var manualSteps: Int = 0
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
            // v3 alanları: yedekte varsa değiştirilir; eski (v1/v2) yedekte yoksa mevcut aktivite verileri KORUNUR.
            if file.profile != nil { for p in try context.fetch(FetchDescriptor<UserProfile>()) { context.delete(p) } }
            if file.manualSteps != nil { for e in try context.fetch(FetchDescriptor<ManualStepEntry>()) { context.delete(e) } }
            if file.activities != nil { for a in try context.fetch(FetchDescriptor<ManualActivity>()) { context.delete(a) } }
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
                ex.imageData = e.imageBase64.flatMap { Data(base64Encoded: $0) }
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
            if let p = file.profile {
                let d = ProfileData(age: p.age, sex: Sex(rawValue: p.sex) ?? .male, heightCm: p.heightCm, weightKg: p.weightKg,
                                    waistCm: p.waistCm, activityLevel: ActivityLevel(rawValue: p.activityLevel) ?? .sedentary,
                                    occupation: Occupation(rawValue: p.occupation) ?? .desk, goal: FitnessGoal(rawValue: p.goal) ?? .recomp,
                                    trainingDaysText: p.trainingDaysText)
                let profile = UserProfile(d)
                profile.calorieAdjustment = p.calorieAdjustment
                profile.adjustmentUpdatedAt = p.adjustmentUpdatedAt
                profile.healthKitEnabled = p.healthKitEnabled
                profile.favoriteKinds = p.favoriteKinds.compactMap(ActivityKind.init(rawValue:))
                context.insert(profile)
            }
            for e in file.manualSteps ?? [] {
                let entry = ManualStepEntry(uid: e.uid, date: e.date, steps: e.steps, source: ManualStepSource(rawValue: e.source) ?? .custom,
                                            minutes: e.minutes, note: e.note,
                                            category: e.category.flatMap(ManualStepCategory.init(rawValue:)) ?? .movement,
                                            startTime: e.startTime)
                context.insert(entry)
            }
            for a in file.activities ?? [] {
                let act = ManualActivity(uid: a.uid, date: a.date, startTime: a.startTime, minutes: a.minutes,
                                         kind: ActivityKind(rawValue: a.kind) ?? .other, intensity: Intensity(rawValue: a.intensity) ?? .moderate,
                                         deviceWorn: a.deviceWorn, isPlanned: a.isPlanned, note: a.note)
                act.kcalOverride = a.kcalOverride
                act.sourceRaw = a.source
                act.sessionUID = a.sessionUID
                act.estimatedKcal = a.estimatedKcal
                act.estimateNote = a.estimateNote
                context.insert(act)
            }
            try context.save()
        } catch {
            // Eklemeler başarısız olursa: geri al ve kullanıcıya bildir.
            context.rollback()
            throw error
        }
        return RestoreSummary(exercises: file.exercises.count, programs: file.programs.count,
                              sessions: file.sessions.count, measurements: file.measurements.count,
                              activities: file.activities?.count ?? 0, manualSteps: file.manualSteps?.count ?? 0)
    }
}

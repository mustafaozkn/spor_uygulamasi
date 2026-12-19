import Foundation

/// v2 özelliklerinin Core birim testleri. main.swift'ten çağrılır.
func runV2Tests() {
    let day: TimeInterval = 86_400
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    // MARK: Birimler
    check(abs(WeightUnit.lb.toKg(45) - 20.41165665) < 0.0001, "lb→kg")
    check(UnitFormat.number(WeightUnit.lb.toKg(45), unit: .lb) == "45", "lb gösterimi yuvarlanır")
    check(UnitFormat.weight(32.5, unit: .kg) == "32,5 kg", "kg format")
    check(UnitFormat.parseToKg("100", unit: .lb).map { abs($0 - 45.359237) < 0.0001 } == true, "lb girişi kg'a çevrilir")
    check(UnitFormat.volume(12_000, unit: .kg) == "12,0 t", "hacim t")
    check(WeightOptions.parseList("5 7,5 10") == [5, 7.5, 10], "liste: boşluk + ondalık virgül")
    check(WeightOptions.parseList("5,7.5,10") == [5, 7.5, 10], "liste: virgül ayırıcı + ondalık nokta")
    check(WeightOptions.range(from: 5, to: 15, step: 2.5) == [5, 7.5, 10, 12.5, 15], "aralık")

    // MARK: Kullanılabilir ağırlıklar
    let stack = WeightOptions(available: [20, 25, 30, 35], step: 2.5)
    check(stack.next(above: 25) == 30, "liste: bir üst")
    check(stack.next(above: 35) == nil, "liste: en üstte")
    check(stack.next(below: 25) == 20, "liste: bir alt")
    check(stack.reduced(from: 35, byFraction: 0.1) == 30, "liste: %10 azalt → en yakın alt")
    let stepOnly = WeightOptions(step: 2.5)
    check(stepOnly.next(above: 30) == 32.5, "adım: üst")
    check(stepOnly.reduced(from: 50, byFraction: 0.1) == 45, "adım: %10 azalt")

    // MARK: Öneri motoru
    let target = ExerciseTarget(plannedSets: 3, repsMin: 8, repsMax: 12, targetRIR: 2)
    func sess(_ d: Double, _ w: Double, _ reps: [Int], rir: Double? = nil) -> SessionPerformance {
        SessionPerformance(date: t0.addingTimeInterval(d * day), sets: reps.map { PerformedSet(weight: w, reps: $0, rir: rir) })
    }
    var r = ProgressionEngine.evaluate(target: target, history: [sess(10, 30, [12, 12, 12], rir: 2)], options: stepOnly)
    check(r.decision == .increase && r.suggestedWeight == 32.5 && r.hasWeightChange, "motor: artır")
    check(!r.reasons.isEmpty, "motor: gerekçe var")
    r = ProgressionEngine.evaluate(target: target, history: [sess(10, 30, [12, 12, 12], rir: 0)], options: stepOnly)
    check(r.decision == .hold && !r.hasWeightChange, "motor: üst sınır ama RIR çok düşük → koru")
    r = ProgressionEngine.evaluate(target: target, history: [sess(10, 30, [12, 12, 12])], options: stack)
    check(r.decision == .increase && r.suggestedWeight == 35, "motor: listeye göre artış (30→35)")
    r = ProgressionEngine.evaluate(target: target, history: [sess(10, 35, [12, 12, 12])], options: stack)
    check(r.decision == .hold && r.suggestedWeight == 35, "motor: listede üst yok → koru")
    r = ProgressionEngine.evaluate(target: target, history: [sess(10, 30, [7, 6, 6]), sess(5, 30, [9, 8, 8])], options: stepOnly)
    check(r.decision == .hold, "motor: tek seferlik düşüş → koru")
    r = ProgressionEngine.evaluate(target: target, history: [sess(10, 30, [7, 6, 6]), sess(5, 30, [7, 7, 6])], options: stepOnly)
    check(r.decision == .decrease && r.suggestedWeight == 27.5, "motor: iki kez alt sınır altı → azalt \(r)")
    r = ProgressionEngine.evaluate(target: target, history: [sess(10, 30, [10, 10, 9])], options: stepOnly)
    check(r.decision == .hold && r.headline.contains("7 tekrar"), "motor: koru + kalan tekrar \(r.headline)")
    r = ProgressionEngine.evaluate(target: target, history: [sess(10, 30, [12, 12])], options: stepOnly)
    check(r.decision == .hold && r.reasons.contains { $0.contains("tamamlanmadı") }, "motor: eksik set → koru")
    r = ProgressionEngine.evaluate(target: target, history: [sess(30, 30, [9, 9, 8]), sess(20, 30, [10, 10, 9]), sess(10, 30, [11, 10, 10])], options: stepOnly)
    check(r.trend == .declining, "motor: düşüş eğilimi")
    r = ProgressionEngine.evaluate(target: target, history: [], options: stepOnly)
    check(r.decision == .noData, "motor: veri yok")
    let timed = ExerciseTarget(plannedSets: 2, repsMin: 0, repsMax: 0, tracking: .time, durationMin: 30, durationMax: 45)
    r = ProgressionEngine.evaluate(target: timed, history: [SessionPerformance(date: t0, sets: [PerformedSet(weight: nil, reps: nil, durationSeconds: 45), PerformedSet(weight: nil, reps: nil, durationSeconds: 50)])], options: stepOnly)
    check(r.decision == .increase && r.suggestedWeight == nil, "motor: süre hedefi aşıldı → zorlaştır")
    let lbR = ProgressionEngine.evaluate(target: target, history: [sess(1, WeightUnit.lb.toKg(100), [12, 12, 12])],
                                         options: WeightOptions(step: WeightUnit.lb.toKg(5)), unit: .lb)
    check(lbR.headline.contains("100 lb → 105 lb"), "motor: lb gösterimi \(lbR.headline)")

    // MARK: Süre dağılımı
    let s = t0
    let timedSets = [
        TimedSet(exerciseKey: "a", startedAt: s.addingTimeInterval(60), completedAt: s.addingTimeInterval(100)),   // set 40
        TimedSet(exerciseKey: "a", startedAt: s.addingTimeInterval(190), completedAt: s.addingTimeInterval(230)),  // dinlenme 90, set 40
        TimedSet(exerciseKey: "b", startedAt: s.addingTimeInterval(350), completedAt: s.addingTimeInterval(380)),  // geçiş 120, set 30
        TimedSet(exerciseKey: "b", startedAt: nil, completedAt: s.addingTimeInterval(500)),                        // ölçülmedi 120
        TimedSet(exerciseKey: "b", startedAt: s.addingTimeInterval(2000), completedAt: s.addingTimeInterval(2030)), // mola 1500, set 30
    ]
    let b = SessionTiming.breakdown(sets: timedSets, sessionStart: s, sessionEnd: s.addingTimeInterval(2100))
    check(b.setTime == 140 && b.measuredSetCount == 4, "süre: set \(b.setTime)")
    check(b.rest == 90 && b.restCount == 1, "süre: dinlenme \(b.rest)")
    check(b.transition == 120 && b.transitionCount == 1, "süre: geçiş")
    check(b.unmeasured == 120 && b.unmeasuredCount == 1, "süre: ölçülmeyen")
    check(b.pauses == 1500 && b.pauseCount == 1, "süre: mola")
    check(b.other == 2100 - 140 - 90 - 120 - 120 - 1500, "süre: diğer")
    let legacy = SessionTiming.breakdown(sets: [TimedSet(exerciseKey: "a", startedAt: nil, completedAt: s.addingTimeInterval(100)),
                                                TimedSet(exerciseKey: "a", startedAt: nil, completedAt: s.addingTimeInterval(250))],
                                         sessionStart: s, sessionEnd: s.addingTimeInterval(300))
    check(!legacy.hasMeasurements && legacy.averageRest == nil && legacy.unmeasured == 150, "süre: eski kayıt tahmin edilmez")

    // MARK: Vücut istatistikleri
    let weights = [DatedValue(date: t0, value: 80), DatedValue(date: t0.addingTimeInterval(day), value: 82),
                   DatedValue(date: t0.addingTimeInterval(8 * day), value: 79)]
    let ma = BodyStats.movingAverage(weights)
    check(ma.map(\.value) == [80, 81, 79], "7 günlük ortalama \(ma.map(\.value))")
    check(BodyStats.change(weights, days: 7, smoothed: true) == -2, "haftalık değişim (ortalama)")
    check(BodyStats.change(weights, days: 30, smoothed: false) == nil, "aylık değişim: veri yok")

    // MARK: Kas setleri
    let ms = MuscleStats.summarize([MuscleSetInput(primary: "Chest", secondary: ["Triceps", "Shoulders"], sets: 3),
                                    MuscleSetInput(primary: "Triceps", secondary: [], sets: 2)])
    let tri = ms.first { $0.muscle == "Triceps" }
    check(tri?.direct == 2 && tri?.indirect == 1.5, "kas: triceps doğrudan 2 + dolaylı 1,5")
    check(ms.first?.muscle == "Chest", "kas: sıralama")

    // MARK: Plan uyumu
    let pa = PlanAdherence.combine([(3, 3), (3, 1), (0, 2)])
    check(pa.planned == 6 && pa.completedTowardPlan == 4 && pa.skipped == 2 && pa.extra == 2, "plan uyumu")

    // MARK: Şema 1.1 + 1.0 uyumu
    let v11 = """
    {"schema_version":"1.1","program_id":"home_core","program_version":1,"name":"Core","category":"home","routine_type":"core","weight_unit":"lb",
     "workouts":[{"id":"core","name":"Core","exercises":[
       {"exercise_id":"plank","name":"Plank","sets":3,"duration_seconds_min":30,"duration_seconds_max":45,"rest_seconds":30,"muscle_group":"Core","equipment":"bodyweight"},
       {"exercise_id":"side_plank","name":"Side Plank","sets":2,"tracking":"time","duration_seconds":20,"per_side":true,"rest_seconds":30},
       {"exercise_id":"dumbbell_split_squat","name":"Split Squat","sets":2,"reps_min":8,"reps_max":10,"per_side":true,"target_weight":20,"rest_seconds":60}
     ]}]}
    """
    let r11 = ProgramSchema.validate(text: v11)
    check(r11.isValid && r11.warnings.filter { $0.path == "schema_version" }.isEmpty, "şema 1.1 geçerli \(r11.errors)")
    if let d = r11.draft {
        let ex = d.workouts[0].exercises
        check(d.category == "home" && d.routineType == "core", "kategori/rutin tipi")
        check(ex[0].tracking == .time && ex[0].durationMin == 30 && ex[0].durationMax == 45, "süre bazlı (otomatik algı)")
        check(ex[1].perSide && ex[1].tracking == .time && ex[1].durationMax == 20, "taraf bazlı süre")
        check(ex[2].perSide && ex[2].tracking == .reps, "taraf bazlı tekrar")
        check(abs((ex[2].targetWeight ?? 0) - WeightUnit.lb.toKg(20)) < 0.0001, "hedef ağırlık lb→kg")
        let json = try! ProgramDocument(draft: d).jsonString()
        let back = ProgramSchema.validate(text: json)
        check(back.isValid && back.draft?.workouts == d.workouts && back.draft?.category == "home", "1.1 export roundtrip")
        check(json.contains("\"target_weight\" : 20"), "export hedef ağırlık programın biriminde")
    }
    let badTime = ProgramSchema.validate(text: """
    {"schema_version":"1.1","program_id":"x","program_version":1,"name":"x","workouts":[{"id":"A","exercises":[{"exercise_id":"plank","name":"Plank","sets":3,"tracking":"time"}]}]}
    """)
    check(!badTime.isValid && badTime.errors.contains { $0.path.hasSuffix("duration_seconds") }, "süre eksik hatası")
    let v10 = ProgramSchema.validate(text: """
    {"schema_version":"1.0","program_id":"p","program_version":1,"name":"P","workouts":[{"id":"A","exercises":[{"exercise_id":"leg_press","name":"Leg Press","sets":3,"reps_min":10,"reps_max":12,"rest_seconds":120,"muscle_group":"Quadriceps"}]}]}
    """)
    check(v10.isValid && v10.warnings.isEmpty && v10.draft?.category == "gym" && v10.draft?.workouts[0].exercises[0].tracking == .reps, "1.0 aynen çalışır")

    // MARK: Program farkı
    if let old = v10.draft {
        var new = old
        new.programVersion = 2
        new.workouts[0].exercises[0].sets = 4
        new.workouts[0].exercises.append(DraftExercise(entryId: "a_leg_curl", exerciseId: "leg_curl", name: "Leg Curl", sets: 2, warmupSets: 0,
                                                       repsMin: 10, repsMax: 15, restSeconds: 90, targetRIR: nil, muscleGroup: "Hamstrings",
                                                       secondaryMuscles: [], equipment: .machine, alternatives: [], notes: ""))
        new.workouts.append(DraftWorkout(id: "B", name: "Antrenman B", notes: "", exercises: []))
        let diff = ProgramDiff.compute(old: old, new: new)
        let a = diff.days.first { $0.dayId == "A" }
        check(a?.lines.contains { $0.kind == .changed && $0.text.contains("3 × 10-12 → 4 × 10-12") } == true, "fark: set değişikliği \(a?.lines ?? [])")
        check(a?.lines.contains { $0.kind == .added && $0.text.contains("Leg Curl") } == true, "fark: hareket eklendi")
        check(diff.days.contains { $0.dayId == "B" && $0.status == .added }, "fark: gün eklendi")
        var removed = new
        removed.workouts[0].exercises.removeFirst()
        removed.workouts.removeLast()
        let diff2 = ProgramDiff.compute(old: new, new: removed)
        check(diff2.days.first { $0.dayId == "A" }?.lines.contains { $0.kind == .removed } == true, "fark: hareket çıkarıldı")
        check(diff2.days.contains { $0.dayId == "B" && $0.status == .removed }, "fark: gün çıkarıldı")
        check(ProgramDiff.compute(old: old, new: old).isEmpty, "fark: değişiklik yok")
    }

    // MARK: Yedek v1 uyumluluğu
    let v1Backup = """
    {"format":"sportakip-backup","formatVersion":1,"exportedAt":"2026-12-19T09:00:00Z",
     "exercises":[{"exerciseId":"leg_press","name":"Leg Press","muscleGroup":"Quadriceps","secondaryMuscles":[],"equipment":"machine","notes":"","isCustom":false,"createdAt":"2026-12-19T09:00:00Z"}],
     "programs":[],"measurements":[],
     "sessions":[{"uid":"6F1C2B0A-1111-4C3B-9F00-000000000001","programName":"P","dayName":"A","startedAt":"2026-12-19T09:00:00Z","endedAt":"2026-12-19T10:00:00Z","notes":"",
       "exercises":[{"uid":"6F1C2B0A-1111-4C3B-9F00-000000000002","order":0,"exerciseId":"leg_press","name":"Leg Press","muscleGroup":"Quadriceps","equipment":"machine",
         "plannedSets":3,"repsMin":10,"repsMax":12,"restSeconds":120,"alternatives":[],"notes":"",
         "sets":[{"uid":"6F1C2B0A-1111-4C3B-9F00-000000000003","order":0,"kind":"working","weight":100,"reps":12,"isCompleted":true,"completedAt":"2026-12-19T09:10:00Z"}]}]}]}
    """
    do {
        let f = try BackupFile.decode(Data(v1Backup.utf8))
        check(f.sessions.first?.exercises.first?.sets.first?.startedAt == nil && f.exercises.first?.availableWeights == nil, "yedek v1 okunur")
    } catch { check(false, "yedek v1 okunamadı: \(error)") }
    check((try? BackupFile.decode(Data("{\"format\":\"sportakip-backup\",\"formatVersion\":99}".utf8))) == nil, "gelecek yedek sürümü reddedilir")

    // Hacim: dambıl başına
    check(Metrics.volume([PerformedSet(weight: 10, reps: 10)], loadMultiplier: 2) == 200, "dambıl başına hacim ×2")
}

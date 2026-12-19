import Foundation
import SwiftData

/// "ChatGPT için performans verilerimi dışa aktar" özelliği.
enum PerformanceExporter {
    /// - Parameter unit: Dışa aktarılan ağırlıkların birimi (varsayılan: Ayarlar'daki birim).
    ///   Veritabanı kg tutar; burada dönüştürülür.
    static func export(days: Int, context: ModelContext, unit: WeightUnit = AppSettings.unit, now: Date = .now) -> String {
        let since = Calendar.current.date(byAdding: .day, value: -days, to: now) ?? .distantPast
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withFullDate]
        let isoFull = ISO8601DateFormatter()
        func w(_ kg: Double?) -> Double? { kg.map { UnitFormat.roundForDisplay(unit.fromKg($0)) } }
        func secs(_ t: TimeInterval) -> Int { Int(t.rounded()) }

        let active = ProgramImporter.activeProgram(context)
        var programDoc: ProgramDocument?
        if let v = active?.currentVersion, let d = ProgramExporter.draft(for: v, context: context) {
            programDoc = ProgramDocument(draft: d)
        }

        let sessions = HistoryService.finishedSessions(context).filter { $0.startedAt >= since }.reversed()
        let sessionRows: [PerformanceExport.Session] = sessions.map { s in
            let timing = s.timing
            let adherence = s.planAdherence
            // Set başına ölçülen dinlenme: önceki setin bitişi → bu setin başlangıcı (yalnızca başlatılan setlerde)
            let allDone = s.exercises.flatMap { $0.sets.filter(\.isCompleted) }.compactMap { st in st.completedAt.map { (st, $0) } }
                .sorted { $0.1 < $1.1 }
            var restBefore: [UUID: Int] = [:]
            for (i, pair) in allDone.enumerated() where i > 0 {
                if let start = pair.0.startedAt {
                    let gap = start.timeIntervalSince(allDone[i - 1].1)
                    if gap >= 0 && gap <= 15 * 60 { restBefore[pair.0.uid] = secs(gap) }
                }
            }
            return PerformanceExport.Session(
                date: iso.string(from: s.startedAt), workout_id: s.dayId, workout_name: s.dayName,
                program_version: s.programVersion, duration_minutes: s.endedAt.map { Int($0.timeIntervalSince(s.startedAt) / 60) },
                exercises: s.sortedExercises.map { e in
                    let ex = HistoryService.exercise(e.exerciseId, context)
                    let equipment = PerformanceExport.EquipmentInfo(
                        type: e.equipmentRaw, load_mode: e.loadModeRaw,
                        seat_settings: (ex?.seatSettings).flatMap { $0.isEmpty ? nil : $0 },
                        increment: ex.map { w($0.increment) } ?? nil,
                        available_weights: (ex?.availableWeights).flatMap { $0.isEmpty ? nil : $0.compactMap { w($0) } },
                        notes: (ex?.notes).flatMap { $0.isEmpty ? nil : $0 })
                    return PerformanceExport.Exercise(
                        exercise_id: e.exerciseId, name: e.name, target: e.targetText,
                        substituted_for: e.replacedExerciseId,
                        sets: e.sortedSets.map { st in
                            PerformanceExport.SetRow(
                                type: st.kindRaw, weight: w(st.weight), reps: st.reps, rir: st.rir,
                                completed: st.isCompleted, reps_left: st.repsLeft, reps_right: st.repsRight,
                                duration_seconds: st.durationSeconds,
                                started_at: st.startedAt.map { isoFull.string(from: $0) }, completed_at: st.completedAt.map { isoFull.string(from: $0) },
                                set_seconds: st.measuredDuration.map(secs), rest_before_seconds: restBefore[st.uid])
                        },
                        tracking: e.trackingRaw, per_side: e.perSide ? true : nil,
                        planned_sets: e.plannedSetsForAdherence, skipped_sets: e.skippedSets, equipment: equipment)
                },
                category: s.category, started_at: isoFull.string(from: s.startedAt), ended_at: s.endedAt.map { isoFull.string(from: $0) },
                planned_sets: adherence.planned, completed_sets: adherence.completed, skipped_sets: adherence.skipped,
                timing: PerformanceExport.Timing(
                    total_seconds: secs(timing.total), measured_set_seconds: secs(timing.setTime),
                    measured_rest_seconds: secs(timing.rest), measured_transition_seconds: secs(timing.transition),
                    unmeasured_gap_seconds: secs(timing.unmeasured), pause_seconds: secs(timing.pauses),
                    measured_set_count: timing.measuredSetCount, measured_rest_count: timing.restCount,
                    average_rest_seconds: timing.averageRest.map(secs), average_set_seconds: timing.averageSetTime.map(secs)))
        }

        var ids: [String] = []
        for s in sessions { for e in s.sortedExercises where !ids.contains(e.exerciseId) { ids.append(e.exerciseId) } }
        let summaries: [PerformanceExport.ExerciseSummary] = ids.map { id in
            let perf = HistoryService.performances(of: id, context)
            let inPeriod = perf.filter { ($0.session?.startedAt ?? .distantPast) >= since }
            let records = HistoryService.records(for: id, context)
            let last = perf.first
            let history = perf.prefix(5).map { SessionPerformance(date: $0.session?.startedAt ?? .distantPast, sets: $0.performedSets) }
            let options = HistoryService.exercise(id, context)?.weightOptions
                ?? WeightOptions(available: [], step: AppSettings.increment(for: last?.equipment ?? .other))
            let suggestion = last.map { ProgressionEngine.evaluate(target: $0.exerciseTarget, history: Array(history),
                                                                   options: options, unit: unit) }
            return PerformanceExport.ExerciseSummary(
                exercise_id: id, name: last?.name ?? id, sessions_in_period: inPeriod.count,
                last_weight: w(HistoryService.lastUsedWeight(of: id, context)),
                best_estimated_1rm: records.bestEstimated1RM.map { UnitFormat.roundForDisplay(unit.fromKg(($0.value * 10).rounded() / 10)) },
                heaviest_weight: w(records.heaviest?.weight), progression_note: suggestion?.headline,
                progression_decision: suggestion?.decision.rawValue, suggested_weight: w(suggestion?.suggestedWeight),
                progression_reasons: suggestion?.reasons)
        }

        let measurements = ((try? context.fetch(FetchDescriptor<BodyMeasurement>(sortBy: [SortDescriptor(\.date)]))) ?? [])
            .filter { $0.date >= since }
            .map { PerformanceExport.Measurement(date: iso.string(from: $0.date), body_weight: w($0.bodyWeight), waist_cm: $0.waist) }

        let export = PerformanceExport(generated_at: isoFull.string(from: now), period_days: days,
                                       weight_unit: unit.rawValue, active_program: programDoc,
                                       next_workout_id: active?.nextDay?.dayId, sessions: Array(sessionRows),
                                       exercise_summaries: summaries, body_measurements: measurements)
        return (try? export.jsonString()) ?? "{}"
    }
}

enum PromptTemplates {
    static let programRequest = """
    Mevcut fitness hedeflerime, fiziksel durumuma, antrenman geçmişime ve son performans kayıtlarıma göre antrenman programımı güncelle.

    Haftada 2-3 gün spor yapıyorum. Hedefim kas kütlesi kazanmak, bel çevremi azaltmak ve masa başı çalışmanın etkilerine karşı sağlıklı bir vücuda sahip olmak.

    Antrenmanlar en fazla 40-50 dakika sürsün. Program Full Body A-B-C şeklinde sıralı rotasyonla ilerlesin. Core ve karın hareketlerini evde ayrı olarak yapıyorum.

    Yeni programı kişisel fitness uygulamama import edeceğim.

    Aşağıdaki JSON şemasına tamamen uygun, geçerli bir JSON çıktısı üret. Mevcut hareketlerin exercise_id değerlerini değiştirme. Yeni hareketler için benzersiz ve kalıcı kimlikler oluştur (küçük harf, rakam ve alt çizgi; ekipmanı id'de belirt: ör. dumbbell_bench_press, machine_chest_press, barbell_bench_press).

    Hareket sıralamasını, set sayılarını, tekrar aralıklarını, dinlenme sürelerini, kas gruplarını ve varsa alternatif hareketleri belirt.

    Program güncellemesinde program_id değerini koru ve program_version değerini artır.

    Süre bazlı hareketlerde "tracking": "time" ve "duration_seconds_min"/"duration_seconds_max" kullan (reps alanları gerekmez). Tek kol/bacak hareketlerinde "per_side": true ekle.

    Import edilecek çıktıda JSON dışında herhangi bir açıklama veya Markdown bulunmasın.

    Ev rutini (core/esneme) istersem ayrı bir program olarak "category": "home" ve "routine_type": "core" | "stretching" | "mobility" ile üret; ana programı etkilemez.

    ŞEMA (schema_version 1.1 – 1.0 ile uyumlu, yeni alanlar isteğe bağlı):
    {
      "schema_version": "1.1",                 // zorunlu
      "program_id": "full_body_abc",           // zorunlu, kalıcı
      "program_version": 2,                    // zorunlu, her güncellemede artar
      "name": "Full Body A-B-C",               // zorunlu
      "description": "...",
      "days_per_week": { "min": 2, "max": 3 },
      "rotation": "sequential",
      "weight_unit": "kg",
      "exercise_library": [                    // isteğe bağlı: alternatiflerin tam tanımı
        { "exercise_id": "dumbbell_bench_press", "name": "Dumbbell Bench Press", "muscle_group": "Chest", "equipment": "dumbbell" }
      ],
      "workouts": [                            // zorunlu
        {
          "id": "A", "name": "Antrenman A",
          "exercises": [
            {
              "exercise_id": "machine_chest_press",   // zorunlu, kalıcı hareket kimliği
              "name": "Chest Press (Machine)",        // zorunlu
              "sets": 3,                              // zorunlu (çalışma seti)
              "warmup_sets": 1,                       // isteğe bağlı
              "reps_min": 8, "reps_max": 12,          // zorunlu
              "rest_seconds": 120,
              "target_rir": 2,
              "muscle_group": "Chest",
              "equipment": "machine",                 // barbell|dumbbell|machine|cable|smith_machine|kettlebell|bodyweight|band|other
              "alternatives": ["dumbbell_bench_press"],
              "target_weight": 30,                    // isteğe bağlı: başlangıç ağırlığı (weight_unit)
              "notes": ""
            }
          ]
        }
      ]
    }
    """

    static let performanceIntro = """
    Aşağıda kişisel fitness uygulamamdan dışa aktardığım son antrenman kayıtlarım var. Gerçek performansımı analiz et (yalnızca "measured_" ile başlayan süreler gerçek ölçümdür; skipped_sets yapılmayan setlerdir, equipment kullanılabilir ağırlıkları gösterir); ağırlık artışlarını ve program değişikliklerini planla. Ardından, daha önce verdiğin şemaya tamamen uygun ve uygulamama doğrudan import edebileceğim yeni program JSON'unu üret (program_id aynı kalsın, program_version artsın, mevcut exercise_id değerlerini değiştirme).

    """
}

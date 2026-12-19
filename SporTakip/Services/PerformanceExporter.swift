import Foundation
import SwiftData

/// "ChatGPT için performans verilerimi dışa aktar" özelliği.
enum PerformanceExporter {
    static func export(days: Int, context: ModelContext) -> String {
        let since = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .distantPast
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withFullDate]

        let programs = (try? context.fetch(FetchDescriptor<Program>())) ?? []
        let active = programs.first(where: \.isActive)
        var programDoc: ProgramDocument?
        if let v = active?.currentVersion, let d = ProgramExporter.draft(for: v, context: context) {
            programDoc = ProgramDocument(draft: d)
        }

        let sessions = HistoryService.finishedSessions(context).filter { $0.startedAt >= since }.reversed()
        let sessionRows: [PerformanceExport.Session] = sessions.map { s in
            PerformanceExport.Session(
                date: iso.string(from: s.startedAt), workout_id: s.dayId, workout_name: s.dayName,
                program_version: s.programVersion, duration_minutes: s.endedAt.map { Int($0.timeIntervalSince(s.startedAt) / 60) },
                exercises: s.sortedExercises.map { e in
                    PerformanceExport.Exercise(exercise_id: e.exerciseId, name: e.name,
                                               target: "\(e.plannedSets)x\(e.repsText)",
                                               substituted_for: e.replacedExerciseId,
                                               sets: e.sortedSets.filter(\.isCompleted).map {
                                                   PerformanceExport.SetRow(type: $0.kindRaw, weight: $0.weight, reps: $0.reps, rir: $0.rir)
                                               })
                })
        }

        var ids: [String] = []
        for s in sessions { for e in s.sortedExercises where !ids.contains(e.exerciseId) { ids.append(e.exerciseId) } }
        let summaries: [PerformanceExport.ExerciseSummary] = ids.map { id in
            let perf = HistoryService.performances(of: id, context)
            let inPeriod = perf.filter { ($0.session?.startedAt ?? .distantPast) >= since }
            let records = HistoryService.records(for: id, context)
            let last = perf.first
            let advice = last.map { HistoryService.progressionAdvice(for: $0, previous: $0) }
            return PerformanceExport.ExerciseSummary(
                exercise_id: id, name: last?.name ?? id, sessions_in_period: inPeriod.count,
                last_weight: HistoryService.lastUsedWeight(of: id, context),
                best_estimated_1rm: records.bestEstimated1RM.map { ($0.value * 10).rounded() / 10 },
                heaviest_weight: records.heaviest?.weight, progression_note: advice?.message)
        }

        let measurements = ((try? context.fetch(FetchDescriptor<BodyMeasurement>(sortBy: [SortDescriptor(\.date)]))) ?? [])
            .filter { $0.date >= since }
            .map { PerformanceExport.Measurement(date: iso.string(from: $0.date), body_weight: $0.bodyWeight, waist_cm: $0.waist) }

        let export = PerformanceExport(generated_at: ISO8601DateFormatter().string(from: .now), period_days: days,
                                       weight_unit: active?.weightUnit ?? "kg", active_program: programDoc,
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

    Import edilecek çıktıda JSON dışında herhangi bir açıklama veya Markdown bulunmasın.

    ŞEMA (schema_version 1.0):
    {
      "schema_version": "1.0",                 // zorunlu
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
              "notes": ""
            }
          ]
        }
      ]
    }
    """

    static let performanceIntro = """
    Aşağıda kişisel fitness uygulamamdan dışa aktardığım son antrenman kayıtlarım var. Gerçek performansımı analiz et; ağırlık artışlarını ve program değişikliklerini planla. Ardından, daha önce verdiğin şemaya tamamen uygun ve uygulamama doğrudan import edebileceğim yeni program JSON'unu üret (program_id aynı kalsın, program_version artsın, mevcut exercise_id değerlerini değiştirme).

    """
}

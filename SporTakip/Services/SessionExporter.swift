import Foundation
import SwiftData

/// Geçmişteki tek bir antrenmanı analiz için dışa aktarır (ChatGPT için JSON veya tablo için CSV).
/// Sağlık verisi içermez; uygulama hiçbir yere göndermez.
enum SessionExporter {
    enum Format: String, CaseIterable, Identifiable {
        case chatgpt, json, csv
        var id: String { rawValue }
        var title: String {
            switch self {
            case .chatgpt: return "ChatGPT ile analiz (metin)"
            case .json: return "JSON dosyası"
            case .csv: return "CSV tablo (Excel/Numbers)"
            }
        }
        var systemImage: String {
            switch self {
            case .chatgpt: return "text.bubble"
            case .json: return "curlybraces"
            case .csv: return "tablecells"
            }
        }
    }

    static func fileName(_ s: WorkoutSession, format: Format) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HHmm"
        let id = (s.dayId ?? s.dayName).lowercased()
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "tr_TR"))
            .map { $0.isLetter || $0.isNumber ? $0 : "_" }
        let ext = format == .csv ? "csv" : (format == .json ? "json" : "txt")
        return "antrenman_\(f.string(from: s.startedAt))_\(String(id)).\(ext)"
    }

    static func export(_ s: WorkoutSession, format: Format, context: ModelContext, unit: WeightUnit = AppSettings.unit,
                       now: Date = .now) -> String {
        switch format {
        case .csv:
            return SessionCSV.make(PerformanceExporter.sessionRow(s, context: context, unit: unit), unit: unit.rawValue)
        case .json:
            return json(s, context: context, unit: unit, now: now)
        case .chatgpt:
            return PromptTemplates.sessionIntro + json(s, context: context, unit: unit, now: now)
        }
    }

    static func make(_ s: WorkoutSession, context: ModelContext, unit: WeightUnit = AppSettings.unit, now: Date = .now) -> SessionExport {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withFullDate]
        let isoFull = ISO8601DateFormatter()
        func w(_ kg: Double?) -> Double? { kg.map { UnitFormat.roundForDisplay(unit.fromKg($0)) } }
        func r1(_ kg: Double?) -> Double? { kg.map { UnitFormat.roundForDisplay(unit.fromKg(($0 * 10).rounded() / 10)) } }

        let row = PerformanceExporter.sessionRow(s, context: context, unit: unit)
        let allSets = s.exercises.flatMap(\.sets).filter(\.isCompleted)
        let totals = SessionExport.Totals(
            working_sets: s.completedWorkingSets.count,
            warmup_sets: allSets.filter { $0.kind == .warmup }.count,
            total_reps: s.totalReps,
            volume: UnitFormat.roundForDisplay(unit.fromKg(s.totalVolume)))

        let analysis: [SessionExport.ExerciseAnalysis] = s.sortedExercises.map { e in
            let working = e.completedWorkingSets
            var best: SetEntry?
            var bestE1: Double = 0
            for st in working {
                guard let wt = st.weight, let r = st.reps else { continue }
                let v = Metrics.estimatedOneRepMax(weight: wt, reps: r)
                if v > bestE1 { bestE1 = v; best = st }
            }
            // Bu antrenmandan ÖNCEKİ kayıtlar (yeniden eskiye)
            let prior = HistoryService.performances(of: e.exerciseId, context, excluding: s.uid, before: s.startedAt)
            let prev = prior.first
            var prevE1: Double = 0
            for st in prev?.completedWorkingSets ?? [] {
                if let wt = st.weight, let r = st.reps { prevE1 = max(prevE1, Metrics.estimatedOneRepMax(weight: wt, reps: r)) }
            }
            let priorBest = PersonalRecords.compute(sessions: prior.map { ($0.session?.startedAt ?? .distantPast, $0.performedSets) })
                .bestEstimated1RM?.value
            // Bu antrenman dahil son 5 kayıtla bir sonraki öneri
            var history = [SessionPerformance(date: s.startedAt, sets: e.performedSets)]
            history += prior.prefix(4).map { SessionPerformance(date: $0.session?.startedAt ?? .distantPast, sets: $0.performedSets) }
            let options = HistoryService.exercise(e.exerciseId, context)?.weightOptions
                ?? WeightOptions(available: [], step: AppSettings.increment(for: e.equipment))
            let next = working.isEmpty ? nil
                : ProgressionEngine.evaluate(target: e.exerciseTarget, history: history, options: options, unit: unit)
            let prevRow = prev.map { PerformanceExporter.sessionRow($0.session!, context: context, unit: unit) }
            let prevSets = prevRow?.exercises.first { $0.exercise_id == e.exerciseId }?.sets.filter { $0.completed != false }

            return SessionExport.ExerciseAnalysis(
                exercise_id: e.exerciseId, name: e.name,
                best_set: best.map { Fmt.setText($0) + (Fmt.rir($0.rir).map { " " + $0 } ?? "") },
                estimated_1rm: bestE1 > 0 ? r1(bestE1) : nil,
                volume: UnitFormat.roundForDisplay(unit.fromKg(e.volume)),
                previous_date: prev?.session.map { iso.string(from: $0.startedAt) },
                previous_sets: prevSets,
                previous_estimated_1rm: prevE1 > 0 ? r1(prevE1) : nil,
                previous_volume: prev.map { UnitFormat.roundForDisplay(unit.fromKg($0.volume)) },
                prior_best_estimated_1rm: r1(priorBest),
                is_estimated_1rm_record: bestE1 > 0 ? bestE1 > (priorBest ?? 0) + 0.01 : nil,
                next_suggestion: next?.headline, next_decision: next?.decision.rawValue,
                next_suggested_weight: w(next?.suggestedWeight))
        }

        let measurements = (try? context.fetch(FetchDescriptor<BodyMeasurement>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        let endOfDay = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: s.startedAt)) ?? s.startedAt
        let bw = measurements.first { $0.date < endOfDay && $0.bodyWeight != nil }?.bodyWeight

        return SessionExport(generated_at: isoFull.string(from: now), weight_unit: unit.rawValue, session: row, totals: totals,
                             body_weight: w(bw), notes: s.notes.isEmpty ? nil : s.notes, exercise_analysis: analysis)
    }

    static func json(_ s: WorkoutSession, context: ModelContext, unit: WeightUnit = AppSettings.unit, now: Date = .now) -> String {
        (try? make(s, context: context, unit: unit, now: now).jsonString()) ?? "{}"
    }
}

/// Dışa aktarma sayfasında gösterilecek içerik
struct ExportItem: Identifiable {
    let id = UUID()
    var title: String
    var text: String
    var fileName: String
    var header: String?
}

extension SessionExporter {
    static func item(_ s: WorkoutSession, format: Format, context: ModelContext) -> ExportItem {
        let header: String
        switch format {
        case .chatgpt:
            header = "Analiz isteği + antrenman verisi. Kopyalayıp ChatGPT'ye yapıştır. Sağlık verisi içermez; uygulama hiçbir yere göndermez."
        case .json:
            header = "Set, tekrar, RIR, ölçülen süreler, bir önceki kayıtla karşılaştırma ve sonraki öneri."
        case .csv:
            header = "Her satır bir set. Numbers, Excel veya Google Sheets ile açabilirsin (ayırıcı virgül, ondalık nokta)."
        }
        return ExportItem(title: "\(s.dayName) · \(Fmt.short(s.startedAt))",
                          text: export(s, format: format, context: context),
                          fileName: fileName(s, format: format), header: header)
    }
}

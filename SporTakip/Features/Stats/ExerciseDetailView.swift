import Charts
import SwiftData
import SwiftUI

/// Geçmişi olan hareketlerin listesi (exercise_id bazında).
struct ExerciseListView: View {
    @Query(sort: \SessionExercise.name) private var sessionExercises: [SessionExercise]
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""

    private struct Item: Identifiable {
        var id: String
        var name: String
        var detail: String
        var count: Int
        var last: Date
    }

    private var items: [Item] {
        var byId: [String: (count: Int, last: Date, name: String)] = [:]
        for se in sessionExercises {
            guard let s = se.session, s.isFinished, se.sets.contains(where: \.isCompleted) else { continue }
            let cur = byId[se.exerciseId]
            byId[se.exerciseId] = ((cur?.count ?? 0) + 1, max(cur?.last ?? .distantPast, s.startedAt), cur?.name ?? se.name)
        }
        let catalog = Dictionary(exercises.map { ($0.exerciseId, $0) }, uniquingKeysWith: { a, _ in a })
        return byId.map { id, v in
            let ex = catalog[id]
            return Item(id: id, name: ex?.name ?? v.name,
                        detail: "\(ex?.equipment.displayName ?? "") · \(v.count) antrenman · son \(Fmt.relative(v.last))",
                        count: v.count, last: v.last)
        }
        .filter { search.isEmpty || ProgramImporter.normalize($0.name).contains(ProgramImporter.normalize(search)) }
        .sorted { $0.last > $1.last }
    }

    var body: some View {
        List {
            if items.isEmpty {
                EmptyStateView(systemImage: "chart.xyaxis.line", title: "Kayıt yok", message: "Antrenman tamamladıkça hareket gelişimin burada görünür.")
                    .listRowBackground(Color.clear)
            }
            ForEach(items) { item in
                NavigationLink { ExerciseDetailView(exerciseId: item.id) } label: {
                    HStack(spacing: 12) {
                        ExerciseThumbnail(exerciseId: item.id, name: item.name, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                            Text(item.detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Hareket ara")
        .navigationTitle("Hareketler")
    }
}

enum ExerciseMetric: String, CaseIterable, Identifiable {
    case topWeight, e1rm, volume, reps, duration
    var id: String { rawValue }
    var title: String {
        switch self {
        case .topWeight: return "Ağırlık"
        case .e1rm: return "1RM"
        case .volume: return "Hacim"
        case .reps: return "Tekrar"
        case .duration: return "Süre"
        }
    }
    /// Gösterim birimi (ağırlıklar seçili birimde)
    var unit: String {
        switch self {
        case .reps: return ""
        case .duration: return " sn"
        default: return " \(Fmt.unit.symbol)"
        }
    }
    var isWeight: Bool { self == .topWeight || self == .e1rm || self == .volume }
    static func available(for tracking: TrackingType) -> [ExerciseMetric] {
        tracking == .time ? [.duration, .topWeight] : [.topWeight, .e1rm, .volume, .reps]
    }
}

struct ExerciseDetailView: View {
    var exerciseId: String
    @Environment(\.modelContext) private var context
    @State private var metric: ExerciseMetric = .topWeight
    @State private var performances: [SessionExercise] = []
    @State private var records = PersonalRecords(repsAtWeight: [])
    @State private var exercise: Exercise?
    @State private var selectedDate: Date?
    @State private var showProfile = false

    private struct Point: Identifiable {
        var id: Date { date }
        var date: Date
        var value: Double
    }

    private var points: [Point] {
        performances.compactMap { p -> Point? in
            guard let date = p.session?.startedAt else { return nil }
            let working = p.completedWorkingSets
            guard !working.isEmpty else { return nil }
            let v: Double
            switch metric {
            case .topWeight: v = working.compactMap(\.weight).max() ?? 0
            case .e1rm: v = working.map { Metrics.estimatedOneRepMax(weight: $0.weight ?? 0, reps: $0.reps ?? 0) }.max() ?? 0
            case .volume: v = p.volume
            case .reps: v = Double(working.compactMap(\.reps).reduce(0, +))
            case .duration: v = Double(working.compactMap(\.durationSeconds).max() ?? 0)
            }
            let shown = metric.isWeight ? Fmt.unit.fromKg(v) : v
            return Point(date: date, value: (shown * 10).rounded() / 10)
        }
        .sorted { $0.date < $1.date }
    }

    private var selectedPoint: Point? {
        guard let selectedDate else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 12) {
                        ExerciseThumbnail(exerciseId: exerciseId, name: performances.first?.name ?? "",
                                          muscleGroup: performances.first?.muscleGroup ?? "", size: 64)
                        Text(exercise?.name ?? performances.first?.name ?? exerciseId).font(.title2.weight(.bold))
                    }
                    HStack(spacing: 6) {
                        Pill(text: exercise?.equipment.displayName ?? "–", color: .secondary)
                        Pill(text: MuscleNames.display(exercise?.muscleGroup ?? performances.first?.muscleGroup ?? ""), color: .secondary)
                        Pill(text: exerciseId, color: .secondary)
                    }
                    HStack(spacing: 10) {
                        StatTile(title: "Son ağırlık", value: HistoryService.lastUsedWeight(of: exerciseId, context).map(Fmt.weight) ?? "–")
                        StatTile(title: "Antrenman", value: "\(performances.count)")
                    }
                    if let last = performances.first {
                        // Bir sonraki antrenman için öneri (son kaydın hedefiyle)
                        let advice = HistoryService.suggestion(for: last, context, includeOwnSession: true)
                        Label(advice.headline, systemImage: "lightbulb").font(.footnote).foregroundStyle(.secondary)
                    }
                    if let ex = exercise, !ex.equipmentSnapshot.isEmpty || !ex.formNotes.isEmpty {
                        if !ex.equipmentSnapshot.isEmpty { Label(ex.equipmentSnapshot, systemImage: "slider.horizontal.3").font(.footnote) }
                        if !ex.formNotes.isEmpty { Label(ex.formNotes, systemImage: "figure.strengthtraining.traditional").font(.footnote).foregroundStyle(.secondary) }
                    }
                    Button { showProfile = true } label: { Label("Ekipman ayarları", systemImage: "slider.horizontal.3") }
                        .font(.subheadline)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            Section {
                Picker("Metrik", selection: $metric) {
                    ForEach(ExerciseMetric.available(for: performances.first?.tracking ?? .reps)) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                chart
            } header: {
                Text("Gelişim")
            }

            Section("Kişisel rekorlar") {
                if let h = records.heaviest { recordRow("En ağır set", "\(Fmt.weight(h.weight)) × \(h.reps)", h.date) }
                if let e = records.bestEstimated1RM {
                    recordRow("Tahmini 1RM", Fmt.weight((e.value * 10).rounded() / 10), e.record.date,
                              detail: "\(Fmt.num(e.record.weight)) × \(e.record.reps)")
                }
                if let m = records.mostReps { recordRow("En çok tekrar", "\(m.reps) tekrar", m.date, detail: Fmt.weight(m.weight)) }
                if let v = records.bestSetVolume { recordRow("En yüksek set hacmi", "\(Fmt.num(v.weight)) × \(v.reps)", v.date) }
                if let s = records.bestSessionVolume { recordRow("En yüksek antrenman hacmi", Fmt.volume(s.value), s.date) }
                if records.heaviest == nil && records.mostReps == nil { Text("Henüz rekor yok.").foregroundStyle(.secondary) }
            }

            if !records.repsAtWeight.isEmpty {
                Section("Ağırlığa göre tekrar rekorları") {
                    ForEach(records.repsAtWeight.prefix(10), id: \.weight) { r in
                        HStack {
                            Text(Fmt.weight(r.weight)).monospacedDigit()
                            Spacer()
                            Text("\(r.reps) tekrar").monospacedDigit()
                            Text(Fmt.short(r.date)).font(.caption).foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
                        }
                    }
                }
            }

            Section("Geçmiş") {
                ForEach(performances) { p in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(p.session.map { Fmt.day($0.startedAt) } ?? "").font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("Hedef \(p.targetText)").font(.caption).foregroundStyle(.secondary)
                        }
                        Text(p.sortedSets.filter(\.isCompleted).map { ($0.kind == .warmup ? "I " : "") + Fmt.setText($0) }.joined(separator: "  ·  "))
                            .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(exercise?.name ?? "Hareket")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .sheet(isPresented: $showProfile, onDismiss: load) { ExerciseProfileView(exerciseId: exerciseId) }
    }

    @ViewBuilder
    private var chart: some View {
        let data = points
        if data.count < 2 {
            Text(data.isEmpty ? "Grafik için kayıt yok." : "Grafik için en az iki antrenman gerekli.")
                .font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 80)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                let shown = selectedPoint ?? data.last!
                HStack(alignment: .firstTextBaseline) {
                    Text("\(WeightFormat.string(shown.value))\(metric.unit)").font(.title3.weight(.semibold).monospacedDigit())
                    Text(Fmt.day(shown.date)).font(.caption).foregroundStyle(.secondary)
                }
                Chart {
                    ForEach(data) { p in
                        LineMark(x: .value("Tarih", p.date), y: .value(metric.title, p.value))
                            .foregroundStyle(Color.accentColor)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Tarih", p.date), y: .value(metric.title, p.value))
                            .foregroundStyle(Color.accentColor)
                            .symbolSize(40)
                    }
                    if let sel = selectedPoint {
                        RuleMark(x: .value("Seçili", sel.date))
                            .foregroundStyle(Color.secondary.opacity(0.4))
                            .lineStyle(StrokeStyle(lineWidth: 1))
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(Color.secondary.opacity(0.2))
                        AxisValueLabel()
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                }
                .chartXSelection(value: $selectedDate)
                .frame(height: 200)
            }
            .padding(.vertical, 6)
        }
    }

    private func recordRow(_ title: String, _ value: String, _ date: Date, detail: String? = nil) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(value).font(.subheadline.weight(.semibold).monospacedDigit())
                Text(Fmt.short(date)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func load() {
        exercise = HistoryService.exercise(exerciseId, context)
        performances = HistoryService.performances(of: exerciseId, context)
        if let t = performances.first?.tracking, !ExerciseMetric.available(for: t).contains(metric) {
            metric = ExerciseMetric.available(for: t)[0]
        }
        records = HistoryService.records(for: exerciseId, context)
    }
}

/// Bütün hareketlerin rekor özeti.
struct RecordsView: View {
    @Environment(\.modelContext) private var context
    @State private var rows: [(id: String, name: String, records: PersonalRecords)] = []

    var body: some View {
        List {
            if rows.isEmpty {
                EmptyStateView(systemImage: "trophy", title: "Rekor yok", message: "Antrenman tamamladıkça rekorların burada listelenir.")
                    .listRowBackground(Color.clear)
            }
            ForEach(rows, id: \.id) { row in
                NavigationLink { ExerciseDetailView(exerciseId: row.id) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.name).font(.headline)
                        HStack(spacing: 12) {
                            if let h = row.records.heaviest {
                                Label("\(Fmt.num(h.weight)) × \(h.reps)", systemImage: "scalemass").font(.caption)
                            }
                            if let e = row.records.bestEstimated1RM {
                                Label("1RM \(Fmt.weight((e.value * 10).rounded() / 10))", systemImage: "bolt").font(.caption)
                            }
                            if let m = row.records.mostReps {
                                Label("\(m.reps) tekrar", systemImage: "repeat").font(.caption)
                            }
                        }
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Kişisel rekorlar")
        .onAppear(perform: load)
    }

    private func load() {
        var ids: [String] = []
        var names: [String: String] = [:]
        for s in HistoryService.finishedSessions(context) {
            for e in s.exercises where !ids.contains(e.exerciseId) {
                ids.append(e.exerciseId)
                names[e.exerciseId] = HistoryService.exercise(e.exerciseId, context)?.name ?? e.name
            }
        }
        rows = ids.map { ($0, names[$0] ?? $0, HistoryService.records(for: $0, context)) }
            .filter { $0.records.heaviest != nil || $0.records.mostReps != nil }
            .sorted { $0.name < $1.name }
    }
}

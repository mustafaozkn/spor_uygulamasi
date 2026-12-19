import Charts
import SwiftData
import SwiftUI

/// Aktivite ve enerji istatistikleri (7/30/90 gün)
struct ActivityStatsView: View {
    @Environment(\.modelContext) private var context
    @State private var range = 30

    var body: some View {
        ScrollView {
            content(days: EnergyCalculationService(context: context)
                .days(from: ActivityDay.add(-(range - 1), to: .now), to: .now))
                .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Aktivite istatistikleri")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func content(days: [EnergyDay]) -> some View {
        VStack(spacing: 16) {
            Picker("Dönem", selection: $range) {
                Text("7 gün").tag(7)
                Text("30 gün").tag(30)
                Text("90 gün").tag(90)
            }
            .pickerStyle(.segmented)
            NavigationLink { WeeklyReportView() } label: {
                Label("Haftalık enerji raporu", systemImage: "doc.text.magnifyingglass")
            }
            .buttonStyle(.secondary)
            StepsChartCard(days: days)
            EnergyChartCard(days: days)
            TrainingDaysCard(days: days)
            ActivityMinutesCard(days: days)
            BodyChangeCard(range: range)
            WeeklyAveragesCard(days: days)
            Text("Enerji değerleri tahminidir. Bugün gün sonu öngörüsüyle gösterilir.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct StepPoint: Identifiable {
    let id = UUID()
    let date: Date
    let source: String
    let steps: Double
}

private struct StepsChartCard: View {
    let days: [EnergyDay]

    private var points: [StepPoint] {
        days.flatMap { d -> [StepPoint] in
            var p: [StepPoint] = []
            if let h = d.input.hkSteps { p.append(StepPoint(date: d.date, source: "Apple Health", steps: h)) }
            if d.result.countedManualSteps > 0 { p.append(StepPoint(date: d.date, source: "Manuel (tahmini)", steps: d.result.countedManualSteps)) }
            return p
        }
    }

    private var known: [Double] { days.compactMap(\.result.totalSteps) }
    private var average: Double? { known.isEmpty ? nil : known.reduce(0, +) / Double(known.count) }

    var body: some View {
        Card {
            Label("Adımlar", systemImage: "figure.walk").font(.headline)
            HStack(spacing: 10) {
                StatTile(title: "Günlük ortalama", value: Fmt.steps(average))
                StatTile(title: "Verili gün", value: "\(known.count)/\(days.count)")
            }
            if points.isEmpty {
                Text("Adım verisi yok. Apple Health'i bağla veya manuel adım ekle.").font(.caption).foregroundStyle(.secondary)
            } else {
                Chart(points) { p in
                    BarMark(x: .value("Gün", p.date, unit: .day), y: .value("Adım", p.steps))
                        .foregroundStyle(by: .value("Kaynak", p.source))
                }
                .chartForegroundStyleScale(["Apple Health": Color.pink, "Manuel (tahmini)": Color.orange])
                .frame(height: 180)
            }
            Text("Ortalama yalnızca adım verisi olan günlerden hesaplanır; veri olmayan günler sıfır sayılmaz.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}

private struct EnergyPoint: Identifiable {
    let id = UUID()
    let date: Date
    let series: String
    let kcal: Double
}

private struct EnergyChartCard: View {
    let days: [EnergyDay]

    private var points: [EnergyPoint] {
        days.flatMap { d in
            [EnergyPoint(date: d.date, series: "Tahmini harcama", kcal: d.result.tdee),
             EnergyPoint(date: d.date, series: "Kalori hedefi", kcal: Double(d.target.recommended))]
        }
    }

    private var avgTDEE: Double { days.isEmpty ? 0 : days.reduce(0) { $0 + $1.result.tdee } / Double(days.count) }
    private var avgTarget: Double { days.isEmpty ? 0 : days.reduce(0) { $0 + Double($1.target.recommended) } / Double(days.count) }

    var body: some View {
        Card {
            Label("Tahmini enerji", systemImage: "flame").font(.headline)
            HStack(spacing: 10) {
                StatTile(title: "Ort. harcama", value: Fmt.kcal(avgTDEE))
                StatTile(title: "Ort. hedef", value: Fmt.kcal(avgTarget))
            }
            Chart(points) { p in
                LineMark(x: .value("Gün", p.date, unit: .day), y: .value("kcal", p.kcal))
                    .foregroundStyle(by: .value("Seri", p.series))
                    .interpolationMethod(.monotone)
            }
            .chartForegroundStyleScale(["Tahmini harcama": Color.red, "Kalori hedefi": Color.blue])
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 180)
        }
    }
}

private struct TrainingDaysCard: View {
    let days: [EnergyDay]

    private var training: Int { days.filter(\.hasTraining).count }
    private var gym: Int { days.filter { $0.activities.contains { $0.isFromWorkout } }.count }

    var body: some View {
        Card {
            Label("Antrenman ve dinlenme günleri", systemImage: "calendar").font(.headline)
            HStack(spacing: 10) {
                StatTile(title: "Spor yapılan gün", value: "\(training)")
                StatTile(title: "Dinlenme günü", value: "\(days.count - training)")
                StatTile(title: "Ağırlık antrenmanı", value: "\(gym)")
            }
        }
    }
}

private struct KindMinutes: Identifiable {
    var id: String { kind.rawValue }
    let kind: ActivityKind
    let minutes: Int
}

private struct ActivityMinutesCard: View {
    let days: [EnergyDay]

    /// Yapılan manuel aktiviteler + manuel kayıtla eşleşmeyen Health antrenmanları (aynı aktivite bir kez sayılır)
    private var items: [KindMinutes] {
        var m: [ActivityKind: Int] = [:]
        for d in days {
            let done = d.input.activities.filter { !$0.isPlanned }
            for a in done { m[a.kind, default: 0] += a.minutes }
            let matched = Set(ActivityMatcher.match(done, d.input.hkWorkouts).values)
            for w in d.input.hkWorkouts where !matched.contains(w.id) {
                m[w.kind ?? .other, default: 0] += Int(w.minutes.rounded())
            }
        }
        return m.map { KindMinutes(kind: $0.key, minutes: $0.value) }.sorted { $0.minutes > $1.minutes }
    }

    var body: some View {
        Card {
            Label("Aktivite türüne göre süre", systemImage: "sportscourt").font(.headline)
            if items.isEmpty {
                Text("Bu dönemde aktivite yok.").font(.caption).foregroundStyle(.secondary)
            } else {
                Chart(items) { i in
                    BarMark(x: .value("Dakika", i.minutes), y: .value("Tür", i.kind.title))
                        .annotation(position: .trailing) { Text("\(i.minutes) dk").font(.caption2) }
                }
                .frame(height: CGFloat(items.count) * 34 + 20)
            }
        }
    }
}

private struct BodyChangeCard: View {
    @Environment(\.modelContext) private var context
    let range: Int

    var body: some View {
        let service = EnergyCalculationService(context: context)
        let from = ActivityDay.add(-(range - 1), to: .now)
        let to = ActivityDay.end(.now)
        let weights = service.weightSeries(from: from, to: to)
        let waists = service.waistSeries(from: from, to: to)
        Card {
            Label("Kilo ve bel değişimi", systemImage: "scalemass").font(.headline)
            HStack(spacing: 10) {
                StatTile(title: "Kilo", value: change(weights, unit: "kg"))
                StatTile(title: "Bel", value: change(waists, unit: "cm"))
            }
            Text("İlk ve son ölçüm arasındaki fark (\(weights.count) tartım, \(waists.count) bel ölçümü).")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func change(_ s: [DatedValue], unit: String) -> String {
        guard let a = s.first, let b = s.last, s.count >= 2 else { return "veri yok" }
        return String(format: "%+.1f %@", b.value - a.value, unit)
    }
}

private struct WeekRow: Identifiable {
    var id: Date { start }
    let start: Date
    let summary: WeeklyEnergySummary
}

private struct WeeklyAveragesCard: View {
    let days: [EnergyDay]

    private var weeks: [WeekRow] {
        let g = Dictionary(grouping: days) { CalendarHelper.startOfWeek($0.date) }
        return g.keys.sorted(by: >).map { WeekRow(start: $0, summary: EnergyCalculationService.summarize(g[$0] ?? [])) }
    }

    var body: some View {
        Card {
            Label("Haftalık ortalama enerji", systemImage: "chart.bar").font(.headline)
            ForEach(weeks) { w in
                HStack {
                    VStack(alignment: .leading) {
                        Text(Fmt.week(w.start)).font(.subheadline)
                        Text("\(w.summary.days) gün · \(w.summary.trainingDays) spor günü").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text("harcama \(Fmt.kcal(w.summary.averageTDEE))").font(.caption.monospacedDigit())
                        Text("hedef \(Fmt.kcal(w.summary.averageTarget))").font(.caption.monospacedDigit()).foregroundStyle(.blue)
                    }
                }
                Divider()
            }
        }
    }
}

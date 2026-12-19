import Charts
import SwiftData
import SwiftUI

enum StatsPeriod: String, CaseIterable, Identifiable {
    case week, month, all
    var id: String { rawValue }
    var title: String {
        switch self {
        case .week: return "Bu hafta"
        case .month: return "Bu ay"
        case .all: return "Tümü"
        }
    }
}

struct ProgressScreen: View {
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @State private var period: StatsPeriod = .week
    @State private var muscleWeekOffset = 0

    private var finished: [WorkoutSession] { sessions.filter(\.isFinished) }

    private var periodSessions: [WorkoutSession] {
        switch period {
        case .week: return finished.filter { $0.startedAt >= CalendarHelper.startOfWeek(.now) }
        case .month: return finished.filter { $0.startedAt >= CalendarHelper.startOfMonth(.now) }
        case .all: return finished
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    summaryCard
                    muscleCard
                    weeklyCountCard
                    Card {
                        NavigationLink { ExerciseListView() } label: { navRow("Hareket gelişimi", "chart.xyaxis.line") }
                        Divider()
                        NavigationLink { RecordsView() } label: { navRow("Kişisel rekorlar", "trophy") }
                        Divider()
                        NavigationLink { BodyMeasurementsView() } label: { navRow("Vücut ağırlığı ve bel çevresi", "figure.arms.open") }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("İlerleme")
        }
    }

    private func navRow(_ title: String, _ icon: String) -> some View {
        HStack {
            Label(title, systemImage: icon).foregroundStyle(.primary)
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    // MARK: Özet

    private var summaryCard: some View {
        let list = periodSessions
        let sets = list.reduce(0) { $0 + $1.completedWorkingSets.count }
        let reps = list.reduce(0) { $0 + $1.totalReps }
        let volume = list.reduce(0) { $0 + $1.totalVolume }
        let avgDuration = list.isEmpty ? nil : list.reduce(0) { $0 + $1.duration } / Double(list.count)
        let rests = list.flatMap(\.restIntervals)
        let avgRest = rests.isEmpty ? nil : rests.reduce(0, +) / Double(rests.count)
        return Card {
            Picker("Dönem", selection: $period) {
                ForEach(StatsPeriod.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            HStack(spacing: 10) {
                StatTile(title: "Antrenman", value: "\(list.count)")
                StatTile(title: "Set", value: "\(sets)")
                StatTile(title: "Tekrar", value: "\(reps)")
            }
            HStack(spacing: 10) {
                StatTile(title: "Hacim", value: WeightFormat.volume(volume))
                StatTile(title: "Ort. süre", value: avgDuration.map(Metrics.durationText) ?? "–")
                StatTile(title: "Ort. dinlenme", value: avgRest.map(Metrics.durationText) ?? "–")
            }
        }
    }

    // MARK: Kas grubu bazlı haftalık set

    private struct MuscleSets: Identifiable {
        var id: String { muscle }
        var muscle: String
        var sets: Int
    }

    private var muscleWeekStart: Date {
        CalendarHelper.calendar.date(byAdding: .weekOfYear, value: muscleWeekOffset, to: CalendarHelper.startOfWeek(.now)) ?? .now
    }

    private var muscleData: [MuscleSets] {
        let start = muscleWeekStart
        let end = CalendarHelper.calendar.date(byAdding: .day, value: 7, to: start) ?? start
        var counts: [String: Int] = [:]
        for s in finished where s.startedAt >= start && s.startedAt < end {
            for e in s.exercises {
                let n = e.completedWorkingSets.count
                if n > 0 { counts[MuscleNames.display(e.muscleGroup), default: 0] += n }
            }
        }
        return counts.map { MuscleSets(muscle: $0.key, sets: $0.value) }.sorted { $0.sets > $1.sets }
    }

    private var muscleCard: some View {
        let data = muscleData
        return Card {
            HStack {
                Text("Kas grubu başına set").font(.headline)
                Spacer()
                Button { muscleWeekOffset -= 1 } label: { Image(systemName: "chevron.left").frame(width: 36, height: 36) }
                    .accessibilityLabel("Önceki hafta")
                Button { muscleWeekOffset += 1 } label: { Image(systemName: "chevron.right").frame(width: 36, height: 36) }
                    .disabled(muscleWeekOffset >= 0)
                    .accessibilityLabel("Sonraki hafta")
            }
            Text(Fmt.week(muscleWeekStart)).font(.caption).foregroundStyle(.secondary)
            if data.isEmpty {
                Text("Bu hafta tamamlanan çalışma seti yok.").font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                Chart(data) { item in
                    BarMark(x: .value("Set", item.sets), y: .value("Kas grubu", item.muscle), height: .fixed(16))
                        .foregroundStyle(Color.accentColor)
                        .cornerRadius(4)
                        .annotation(position: .trailing, alignment: .leading) {
                            Text("\(item.sets)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisGridLine().foregroundStyle(Color.secondary.opacity(0.2))
                        AxisValueLabel()
                    }
                }
                .chartYAxis { AxisMarks { _ in AxisValueLabel() } }
                .frame(height: CGFloat(data.count) * 30 + 20)
                Text("Yalnızca tamamlanan çalışma setleri, birincil kas grubuna göre sayılır.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Haftalık antrenman sayısı (son 12 hafta)

    private struct WeekCount: Identifiable {
        var id: Date { week }
        var week: Date
        var count: Int
    }

    private var weeklyCounts: [WeekCount] {
        let cal = CalendarHelper.calendar
        let current = CalendarHelper.startOfWeek(.now)
        let weeks = (0..<12).compactMap { cal.date(byAdding: .weekOfYear, value: -$0, to: current) }.reversed()
        let grouped = Dictionary(grouping: finished) { CalendarHelper.startOfWeek($0.startedAt) }
        return weeks.map { WeekCount(week: $0, count: grouped[$0]?.count ?? 0) }
    }

    private var weeklyCountCard: some View {
        let data = weeklyCounts
        return Card {
            Text("Haftalık antrenman (son 12 hafta)").font(.headline)
            Chart(data) { item in
                BarMark(x: .value("Hafta", item.week, unit: .weekOfYear), y: .value("Antrenman", item.count))
                    .foregroundStyle(Color.accentColor)
                    .cornerRadius(4)
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(Color.secondary.opacity(0.2))
                    AxisValueLabel()
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .weekOfYear, count: 3)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            .frame(height: 140)
        }
    }
}

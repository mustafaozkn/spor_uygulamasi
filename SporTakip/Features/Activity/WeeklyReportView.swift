import Charts
import SwiftData
import SwiftUI

/// Geçmiş günlerin enerji harcamasından haftalık rapor ve gelecek hafta için kalori önerisi
struct WeeklyReportView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [UserProfile]
    @State private var weekStart: Date

    init(initialWeek: Date? = nil) {
        // Varsayılan: hafta başıysa (Pazartesi) geçen hafta, değilse bu hafta
        let now = Date.now
        let thisWeek = CalendarHelper.startOfWeek(now)
        let fallback = ActivityDay.isSameDay(thisWeek, now) ? ActivityDay.add(-7, to: thisWeek) : thisWeek
        _weekStart = State(initialValue: CalendarHelper.startOfWeek(initialWeek ?? fallback))
    }

    private var isCurrentWeek: Bool { weekStart >= CalendarHelper.startOfWeek(.now) }

    var body: some View {
        ScrollView {
            content(report: EnergyCalculationService(context: context).weeklyReport(weekOf: weekStart))
                .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Haftalık rapor")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func content(report: WeeklyReport) -> some View {
        let goal = profiles.first?.goal ?? .recomp
        VStack(spacing: 16) {
            weekNavigator(report)
            ReportSummaryCard(report: report)
            ReportRecommendationCard(report: report, goal: goal)
            ReportCompositionCard(report: report)
            ReportActivityCard(report: report)
            ReportFindingsCard(report: report)
            ShareLink(item: WeeklyReportBuilder.text(report, goal: goal, dayFormatter: Fmt.day)) {
                Label("Raporu paylaş / kopyala", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.secondary)
            Text("Rapor yalnızca tamamlanmış günleri analiz eder; bugün ve gelecek günler ortalamaya girmez. Tüm enerji değerleri tahminidir.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func weekNavigator(_ r: WeeklyReport) -> some View {
        HStack {
            Button { weekStart = ActivityDay.add(-7, to: weekStart) } label: {
                Image(systemName: "chevron.left").font(.headline).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Önceki hafta")
            Spacer()
            VStack(spacing: 2) {
                Text(Fmt.week(r.weekStart)).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                Text(r.isWeekComplete ? "Tamamlanmış hafta" : "Devam ediyor · \(r.analyzedDays) gün analiz edildi")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { weekStart = ActivityDay.add(7, to: weekStart) } label: {
                Image(systemName: "chevron.right").font(.headline).frame(width: 44, height: 44)
            }
            .disabled(isCurrentWeek)
            .accessibilityLabel("Sonraki hafta")
        }
    }
}

private func kcal(_ v: Double?) -> String { v.map(Fmt.kcal) ?? "veri yok" }

private struct ReportSummaryCard: View {
    let report: WeeklyReport

    private var changeText: String? {
        guard let d = report.tdeeChangeFromPrevious else { return nil }
        return "Önceki haftaya göre \(d >= 0 ? "+" : "−")\(Fmt.int(EnergyMath.round10(abs(d)))) kcal/gün"
    }

    var body: some View {
        Card {
            HStack {
                Label("Günlük enerji ihtiyacı", systemImage: "flame").font(.headline)
                Spacer()
                Pill(text: "tahmini", color: .orange)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Ortalama günlük harcama").font(.caption).foregroundStyle(.secondary)
                Text(kcal(report.averageTDEE)).font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                if let c = changeText { Text(c).font(.caption).foregroundStyle(.secondary) }
            }
            HStack(spacing: 10) {
                StatTile(title: "Antrenman günü ort.", value: kcal(report.averageTrainingDayTDEE))
                StatTile(title: "Dinlenme günü ort.", value: kcal(report.averageRestDayTDEE))
            }
            HStack(spacing: 10) {
                StatTile(title: "En yüksek", value: report.highest.map { "\(Fmt.kcal($0.tdee))" } ?? "–")
                StatTile(title: "En düşük", value: report.lowest.map { "\(Fmt.kcal($0.tdee))" } ?? "–")
            }
            if let h = report.highest, let l = report.lowest {
                Text("En yüksek: \(Fmt.dayTitle(h.date)) · En düşük: \(Fmt.dayTitle(l.date))").font(.caption).foregroundStyle(.secondary)
            }
            Text("\(report.analyzedDays) gün analiz edildi; \(report.healthDays) gün Apple Health ölçümüyle, diğerleri tahminle.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct ReportRecommendationCard: View {
    let report: WeeklyReport
    let goal: FitnessGoal

    var body: some View {
        Card {
            Label("Gelecek hafta için öneri", systemImage: "fork.knife").font(.headline)
            if let t = report.nextWeekTarget {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Günlük önerilen alım").font(.caption).foregroundStyle(.secondary)
                    Text("\(Fmt.int(t.recommended)) kcal").font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                }
                HStack(spacing: 10) {
                    StatTile(title: "Koruma (harcama)", value: "\(Fmt.int(t.maintenance)) kcal")
                    StatTile(title: t.totalDeficit >= 0 ? "Hedef açık" : "Hedef fazla", value: "\(Fmt.int(abs(t.totalDeficit))) kcal")
                }
                if let tr = report.nextWeekTrainingDayTarget, let rs = report.nextWeekRestDayTarget {
                    HStack(spacing: 10) {
                        StatTile(title: "Antrenman günü", value: "\(Fmt.int(tr)) kcal", systemImage: "figure.strengthtraining.traditional")
                        StatTile(title: "Dinlenme günü", value: "\(Fmt.int(rs)) kcal", systemImage: "bed.double")
                    }
                }
                Text("Hedef: \(goal.title). Öneri bu haftanın tamamlanmış günlerindeki ortalama harcamadan hesaplandı; günlük ekran ise o günün aktivitesine göre güncellenir.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Öneri için en az bir tamamlanmış gün gerekiyor.").font(.caption).foregroundStyle(.secondary)
            }
            if let a = report.averageTarget {
                Text("Bu haftanın ortalama günlük kalori hedefi: \(Fmt.kcal(a))").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct CompositionItem: Identifiable {
    var id: String { name }
    let name: String
    let kcal: Double
}

private struct ReportCompositionCard: View {
    let report: WeeklyReport

    private var items: [CompositionItem] {
        var out: [CompositionItem] = []
        if let v = report.averageREE { out.append(CompositionItem(name: "Dinlenme (BMR)", kcal: v)) }
        if let v = report.averageMovement { out.append(CompositionItem(name: "Günlük hareket", kcal: v)) }
        if let v = report.averageExercise { out.append(CompositionItem(name: "Spor ve antrenman", kcal: v)) }
        if let v = report.averageTEF { out.append(CompositionItem(name: "Sindirim (TEF)", kcal: v)) }
        return out
    }

    var body: some View {
        Card {
            Label("Harcamanın dağılımı (günlük ort.)", systemImage: "chart.pie").font(.headline)
            if items.isEmpty {
                Text("Veri yok.").font(.caption).foregroundStyle(.secondary)
            } else {
                Chart(items) { i in
                    BarMark(x: .value("kcal", i.kcal), y: .value("Bileşen", i.name))
                        .foregroundStyle(by: .value("Bileşen", i.name))
                        .annotation(position: .trailing) { Text(Fmt.kcalExact(i.kcal)).font(.caption2) }
                }
                .chartLegend(.hidden)
                .frame(height: 170)
            }
        }
    }
}

private struct KindRow: Identifiable {
    var id: String { kind.rawValue }
    let kind: ActivityKind
    let minutes: Int
}

private struct ReportActivityCard: View {
    let report: WeeklyReport

    private var rows: [KindRow] { report.minutesByKind.map { KindRow(kind: $0.kind, minutes: $0.minutes) } }

    var body: some View {
        Card {
            Label("Hareket", systemImage: "figure.walk").font(.headline)
            HStack(spacing: 10) {
                StatTile(title: "Ort. adım", value: Fmt.steps(report.averageSteps))
                StatTile(title: "Spor günü", value: "\(report.trainingDays)/\(report.analyzedDays)")
                StatTile(title: "Toplam süre", value: "\(report.totalActivityMinutes) dk")
            }
            ForEach(rows) { item in
                HStack {
                    Image(systemName: item.kind.systemImage).frame(width: 24).foregroundStyle(Color.accentColor)
                    Text(item.kind.title).font(.subheadline)
                    Spacer()
                    Text("\(item.minutes) dk").font(.subheadline.monospacedDigit())
                }
            }
            if report.stepDays < report.analyzedDays {
                Text("\(report.analyzedDays - report.stepDays) günde adım verisi yok; bu günler ortalamaya sıfır olarak katılmadı.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

private struct ReportFindingsCard: View {
    let report: WeeklyReport

    var body: some View {
        Card {
            Label("Değerlendirme", systemImage: "text.magnifyingglass").font(.headline)
            ForEach(report.findings, id: \.self) { f in
                HStack(alignment: .top, spacing: 6) {
                    Text("•")
                    Text(f)
                }
                .font(.subheadline)
            }
        }
    }
}

import Charts
import SwiftData
import SwiftUI

struct BodyMeasurementsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var measurements: [BodyMeasurement]
    @AppStorage(SettingsKey.weightUnit) private var unitRaw = WeightUnit.kg.rawValue
    @State private var showAdd = false

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .kg }

    private struct Point: Identifiable {
        var id: String { "\(series)-\(date.timeIntervalSince1970)" }
        var date: Date
        var value: Double
        var series: String
    }

    var body: some View {
        List {
            Section {
                Button { showAdd = true } label: { Label("Ölçüm ekle", systemImage: "plus") }
                    .buttonStyle(.primary)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            // İki farklı ölçek → iki ayrı grafik (çift eksen yok)
            let weights = measurements.compactMap { m in m.bodyWeight.map { DatedValue(date: m.date, value: unit.fromKg($0)) } }
            let waists = measurements.compactMap { m in m.waist.map { DatedValue(date: m.date, value: $0) } }
            Section("Vücut ağırlığı (\(unit.symbol))") {
                chart(weights, label: "Kilo", unit: unit.symbol)
            }
            Section("Bel çevresi (cm)") {
                chart(waists, label: "Bel", unit: "cm")
            }
            Section("Kayıtlar") {
                if measurements.isEmpty { Text("Henüz ölçüm yok.").foregroundStyle(.secondary) }
                ForEach(measurements) { m in
                    HStack {
                        Text(Fmt.day(m.date)).font(.subheadline)
                        Spacer()
                        if let w = m.bodyWeight { Text(UnitFormat.weight(w, unit: unit)).monospacedDigit() }
                        if let b = m.waist { Text("\(WeightFormat.string(b)) cm").monospacedDigit().foregroundStyle(.secondary) }
                    }
                }
                .onDelete { idx in
                    for i in idx { context.delete(measurements[i]) }
                    Persistence.save(context, "Ölçüm silme")
                }
            }
        }
        .navigationTitle("Vücut ölçüleri")
        .sheet(isPresented: $showAdd) { AddMeasurementView(last: measurements.first) }
    }

    private func changeText(_ v: Double?, unit: String) -> String {
        v.map { Fmt.signed(($0 * 10).rounded() / 10, suffix: " \(unit)") } ?? "–"
    }

    @ViewBuilder
    private func chart(_ raw: [DatedValue], label: String, unit: String) -> some View {
        let data = raw.sorted { $0.date < $1.date }
        if data.count < 2 {
            Text(data.isEmpty ? "Kayıt yok." : "Son: \(WeightFormat.string(UnitFormat.roundForDisplay(data[0].value))) \(unit). Grafik için en az iki ölçüm gerekli.")
                .font(.subheadline).foregroundStyle(.secondary)
        } else {
            let average = BodyStats.movingAverage(data, windowDays: 7)
            let points = data.map { Point(date: $0.date, value: $0.value, series: "Ölçüm") }
                + average.map { Point(date: $0.date, value: $0.value, series: "7 gün ort.") }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(WeightFormat.string(UnitFormat.roundForDisplay(data.last!.value))) \(unit)")
                        .font(.title3.weight(.semibold).monospacedDigit())
                    if let avg = average.last {
                        Text("7 gün ort. \(WeightFormat.string((avg.value * 10).rounded() / 10)) \(unit)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 10) {
                    StatTile(title: "Haftalık değişim", value: changeText(BodyStats.change(data, days: 7, smoothed: true), unit: unit))
                    StatTile(title: "Aylık değişim", value: changeText(BodyStats.change(data, days: 30, smoothed: true), unit: unit))
                }
                Chart(points) { p in
                    LineMark(x: .value("Tarih", p.date), y: .value(label, p.value))
                        .foregroundStyle(by: .value("Seri", p.series))
                        .lineStyle(StrokeStyle(lineWidth: p.series == "Ölçüm" ? 1.5 : 3, lineCap: .round, lineJoin: .round))
                    if p.series == "Ölçüm" {
                        PointMark(x: .value("Tarih", p.date), y: .value(label, p.value))
                            .foregroundStyle(by: .value("Seri", p.series))
                            .symbolSize(24)
                    }
                }
                .chartForegroundStyleScale(["Ölçüm": Color.secondary.opacity(0.6), "7 gün ort.": Color.accentColor])
                .chartLegend(position: .top, alignment: .leading)
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(Color.secondary.opacity(0.2))
                        AxisValueLabel()
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)) }
                }
                .frame(height: 180)
                Text("Değişimler 7 günlük hareketli ortalamaya göre hesaplanır; günlük dalgalanmalar etkisini azaltır.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
        }
    }
}

struct AddMeasurementView: View {
    var last: BodyMeasurement?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var weight = ""
    @State private var waist = ""
    private var unit: WeightUnit { AppSettings.unit }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Tarih", selection: $date)
                HStack {
                    Text("Vücut ağırlığı")
                    Spacer()
                    TextField(last?.bodyWeight.map { UnitFormat.number($0, unit: unit) } ?? unit.symbol, text: $weight)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 100)
                    Text(unit.symbol).foregroundStyle(.secondary)
                }
                HStack {
                    Text("Bel çevresi")
                    Spacer()
                    TextField(last?.waist.map(WeightFormat.string) ?? "cm", text: $waist)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 100)
                    Text("cm").foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Ölçüm ekle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        // Veritabanında her zaman kg
                        context.insert(BodyMeasurement(date: date, bodyWeight: UnitFormat.parseToKg(weight, unit: unit),
                                                       waist: WeightFormat.parse(waist)))
                        if Persistence.save(context, "Ölçüm") { dismiss() }
                    }
                    .disabled(WeightFormat.parse(weight) == nil && WeightFormat.parse(waist) == nil)
                }
            }
        }
    }
}

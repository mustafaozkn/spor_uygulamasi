import Charts
import SwiftData
import SwiftUI

struct BodyMeasurementsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \BodyMeasurement.date, order: .reverse) private var measurements: [BodyMeasurement]
    @State private var showAdd = false

    private struct Point: Identifiable {
        var id: Date { date }
        var date: Date
        var value: Double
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
            Section("Vücut ağırlığı (kg)") {
                chart(measurements.compactMap { m in m.bodyWeight.map { Point(date: m.date, value: $0) } }, label: "Kilo", unit: "kg")
            }
            Section("Bel çevresi (cm)") {
                chart(measurements.compactMap { m in m.waist.map { Point(date: m.date, value: $0) } }, label: "Bel", unit: "cm")
            }
            Section("Kayıtlar") {
                if measurements.isEmpty { Text("Henüz ölçüm yok.").foregroundStyle(.secondary) }
                ForEach(measurements) { m in
                    HStack {
                        Text(Fmt.day(m.date)).font(.subheadline)
                        Spacer()
                        if let w = m.bodyWeight { Text("\(WeightFormat.string(w)) kg").monospacedDigit() }
                        if let b = m.waist { Text("\(WeightFormat.string(b)) cm").monospacedDigit().foregroundStyle(.secondary) }
                    }
                }
                .onDelete { idx in
                    for i in idx { context.delete(measurements[i]) }
                    try? context.save()
                }
            }
        }
        .navigationTitle("Vücut ölçüleri")
        .sheet(isPresented: $showAdd) { AddMeasurementView(last: measurements.first) }
    }

    @ViewBuilder
    private func chart(_ raw: [Point], label: String, unit: String) -> some View {
        let data = raw.sorted { $0.date < $1.date }
        if data.count < 2 {
            Text(data.isEmpty ? "Kayıt yok." : "Son: \(WeightFormat.string(data[0].value)) \(unit). Grafik için en az iki ölçüm gerekli.")
                .font(.subheadline).foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                let first = data.first!.value, last = data.last!.value
                HStack(alignment: .firstTextBaseline) {
                    Text("\(WeightFormat.string(last)) \(unit)").font(.title3.weight(.semibold).monospacedDigit())
                    Text("\(Fmt.signed(last - first, suffix: " \(unit)")) (ilk ölçüme göre)").font(.caption).foregroundStyle(.secondary)
                }
                Chart(data) { p in
                    LineMark(x: .value("Tarih", p.date), y: .value(label, p.value))
                        .foregroundStyle(Color.accentColor)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    PointMark(x: .value("Tarih", p.date), y: .value(label, p.value))
                        .foregroundStyle(Color.accentColor)
                        .symbolSize(36)
                }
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
                .frame(height: 170)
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

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Tarih", selection: $date)
                HStack {
                    Text("Vücut ağırlığı")
                    Spacer()
                    TextField(last?.bodyWeight.map(WeightFormat.string) ?? "kg", text: $weight)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 100)
                    Text("kg").foregroundStyle(.secondary)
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
                        context.insert(BodyMeasurement(date: date, bodyWeight: WeightFormat.parse(weight), waist: WeightFormat.parse(waist)))
                        try? context.save()
                        dismiss()
                    }
                    .disabled(WeightFormat.parse(weight) == nil && WeightFormat.parse(waist) == nil)
                }
            }
        }
    }
}

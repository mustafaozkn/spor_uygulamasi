import SwiftUI

/// "Nasıl hesaplandı?": enerji hesabındaki bütün değerler, kaynakları ve formüller.
struct EnergyExplanationView: View {
    let energy: EnergyDay

    private var sections: [ExplanationSection] {
        EnergyExplainer.explain(input: energy.input, result: energy.result, target: energy.target)
    }

    var body: some View {
        List {
            Section {
                Text("Aşağıdaki bütün değerler tahminidir. Apple Health'ten gelen enerji değerleri de iPhone/Apple Watch'ın kendi tahminidir; doğrudan ölçülmüş kalori değildir.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(sections) { section in
                Section {
                    ForEach(section.rows) { row in rowView(row) }
                } header: {
                    Text(section.title)
                } footer: {
                    if let f = section.footer { Text(f) }
                }
            }
        }
        .navigationTitle("Nasıl hesaplandı?")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func rowView(_ row: ExplanationRow) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.label).font(.subheadline)
                Spacer(minLength: 8)
                if !row.value.isEmpty {
                    Text(row.value).font(.subheadline.monospacedDigit().weight(.medium))
                        .multilineTextAlignment(.trailing)
                }
            }
            if let s = row.source {
                Text("Kaynak: \(s)").font(.caption2).foregroundStyle(.secondary)
            }
            if let f = row.formula {
                Text(f).font(.caption.monospaced()).foregroundStyle(.secondary)
            }
            if let n = row.note, !n.isEmpty {
                Text(n).font(.caption).foregroundStyle(.secondary)
            }
        }
        .opacity(row.counted ? 1 : 0.6)
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

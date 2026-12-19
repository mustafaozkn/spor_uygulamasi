import SwiftUI

/// Antrenman süre dağılımı. Yalnızca "set başlat" ile gerçekten ölçülen süreler set süresi /
/// dinlenme / geçiş olarak gösterilir; ölçülmeyen aralıklar ayrı ve açıkça etiketlenir.
struct TimingBreakdownView: View {
    var timing: TimingBreakdown

    var body: some View {
        LabeledContent("Toplam", value: Metrics.durationText(timing.total))
        if timing.hasMeasurements {
            if timing.measuredSetCount > 0 {
                row("Set süresi (ölçülen)", timing.setTime, count: timing.measuredSetCount,
                    average: timing.averageSetTime, unit: "set")
            }
            if timing.restCount > 0 {
                row("Dinlenme (ölçülen)", timing.rest, count: timing.restCount, average: timing.averageRest, unit: "ara")
            }
            if timing.transitionCount > 0 {
                row("Hareket geçişi (ölçülen)", timing.transition, count: timing.transitionCount,
                    average: timing.averageTransition, unit: "geçiş")
            }
        }
        if timing.unmeasuredCount > 0 {
            row("Ölçülmeyen aralıklar", timing.unmeasured, count: timing.unmeasuredCount, average: nil, unit: "aralık")
                .foregroundStyle(.secondary)
        }
        if timing.pauseCount > 0 {
            row("Uzun aralar (15 dk+)", timing.pauses, count: timing.pauseCount, average: nil, unit: "ara")
                .foregroundStyle(.secondary)
        }
        if timing.other > 1 {
            LabeledContent("Diğer (başlangıç, bitiş)", value: Metrics.durationText(timing.other))
                .foregroundStyle(.secondary)
        }
        if !timing.hasMeasurements {
            Text("Bu antrenmanda set başlangıcı kaydedilmedi; set ve dinlenme süreleri ölçülmedi. Setler arası süreler yalnızca tahmini aralık olarak gösterilir. Ölçmek için Ayarlar → \"Set başlangıcını kaydet\".")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func row(_ title: String, _ value: TimeInterval, count: Int, average: TimeInterval?, unit: String) -> some View {
        LabeledContent {
            VStack(alignment: .trailing, spacing: 1) {
                Text(Metrics.durationText(value)).monospacedDigit()
                Text(average.map { "\(count) \(unit) · ort. \(Metrics.durationText($0))" } ?? "\(count) \(unit)")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        } label: { Text(title) }
    }
}

/// Planlanan / tamamlanan set karşılaştırması
struct PlanAdherenceView: View {
    var session: WorkoutSession

    var body: some View {
        let a = session.planAdherence
        if a.planned > 0 {
            LabeledContent("Planlanan set", value: "\(a.planned)")
            LabeledContent("Tamamlanan set", value: "\(a.completed)")
            if a.skipped > 0 { LabeledContent("Atlanan set", value: "\(a.skipped)").foregroundStyle(.orange) }
            if a.extra > 0 { LabeledContent("Plan dışı ek set", value: "\(a.extra)") }
            let ratio = a.ratio ?? 0
            ProgressView(value: min(1, ratio)) { Text("Plan uyumu %\(Int((ratio * 100).rounded()))").font(.caption) }
                .tint(ratio >= 1 ? .green : .orange)
            let skipped = session.sortedExercises.filter { $0.skippedSets > 0 }
            if !skipped.isEmpty {
                Text(skipped.map { "\($0.name): \($0.skippedSets) set atlandı" }.joined(separator: "\n"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        } else {
            Text("Bu antrenman bir programa bağlı değil; plan karşılaştırması yok.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

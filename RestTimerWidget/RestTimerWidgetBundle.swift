import ActivityKit
import SwiftUI
import WidgetKit

/// Kilit ekranı ve Dynamic Island'da dinlenme sayacı.
@main
struct RestTimerWidgetBundle: WidgetBundle {
    var body: some Widget {
        RestTimerLiveActivity()
    }
}

struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivityAttributes.self) { context in
            LockScreenRestView(state: context.state, isStale: context.isStale)
                .activityBackgroundTint(Color.black.opacity(0.75))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Dinlenme", systemImage: "timer").font(.caption.weight(.semibold))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    countdown(context.state, isStale: context.isStale)
                        .font(.title2.weight(.bold).monospacedDigit())
                        .frame(maxWidth: 90)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if !context.state.label.isEmpty {
                        Text("Sıradaki: \(context.state.label)").font(.caption).lineLimit(1)
                    }
                }
            } compactLeading: {
                Image(systemName: "timer").foregroundStyle(.orange)
            } compactTrailing: {
                countdown(context.state, isStale: context.isStale)
                    .monospacedDigit()
                    .frame(maxWidth: 48)
            } minimal: {
                Image(systemName: "timer").foregroundStyle(.orange)
            }
        }
    }
}

@ViewBuilder
private func countdown(_ state: RestActivityAttributes.ContentState, isStale: Bool) -> some View {
    if state.finished || isStale || state.endDate <= .now {
        Text("Bitti")
    } else {
        Text(timerInterval: Date.now...state.endDate, countsDown: true)
            .multilineTextAlignment(.trailing)
    }
}

struct LockScreenRestView: View {
    var state: RestActivityAttributes.ContentState
    var isStale: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: state.finished || isStale ? "bell.fill" : "timer")
                .font(.title)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.finished || isStale ? "Dinlenme bitti" : "Dinlenme")
                    .font(.headline)
                    .foregroundStyle(.white)
                if !state.label.isEmpty {
                    Text("Sıradaki: \(state.label)").font(.subheadline).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                }
            }
            Spacer()
            if !(state.finished || isStale) && state.endDate > .now {
                Text(timerInterval: Date.now...state.endDate, countsDown: true)
                    .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 130)
            }
        }
        .padding(16)
    }
}

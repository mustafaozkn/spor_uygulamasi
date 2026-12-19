import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Dinlenme sayacının Live Activity yönetimi. Ayarlardan kapatılabilir; cihaz desteklemiyorsa
/// veya kullanıcı izin vermediyse sessizce hiçbir şey yapmaz.
enum RestLiveActivity {
    static func start(start: Date, end: Date, label: String) {
        #if canImport(ActivityKit)
        guard AppSettings.liveActivities, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = RestActivityAttributes.ContentState(startDate: start, endDate: end, label: label)
        Task {
            // Tek bir sayaç: önceki aktiviteler kapatılır
            for a in Activity<RestActivityAttributes>.activities where a.activityState == .active {
                await a.update(ActivityContent(state: state, staleDate: end))
                return
            }
            _ = try? Activity.request(attributes: RestActivityAttributes(),
                                      content: ActivityContent(state: state, staleDate: end))
        }
        #endif
    }

    static func update(start: Date, end: Date, label: String) {
        #if canImport(ActivityKit)
        let state = RestActivityAttributes.ContentState(startDate: start, endDate: end, label: label)
        Task {
            for a in Activity<RestActivityAttributes>.activities {
                await a.update(ActivityContent(state: state, staleDate: end))
            }
        }
        #endif
    }

    static func end(showFinished: Bool = false) {
        #if canImport(ActivityKit)
        Task {
            for a in Activity<RestActivityAttributes>.activities {
                if showFinished {
                    var s = a.content.state
                    s.finished = true
                    await a.end(ActivityContent(state: s, staleDate: nil),
                                dismissalPolicy: .after(.now.addingTimeInterval(60)))
                } else {
                    await a.end(nil, dismissalPolicy: .immediate)
                }
            }
        }
        #endif
    }
}

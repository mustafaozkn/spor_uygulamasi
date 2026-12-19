import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// Kilit ekranı / Dynamic Island dinlenme sayacı. Hem uygulama hem widget uzantısı
/// tarafından derlenir (Shared klasörü iki hedefe de bağlıdır).
struct RestActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var startDate: Date
        var endDate: Date
        var label: String
        /// Sayaç bitti mi (bitince kısa süre "Dinlenme bitti" gösterilir)
        var finished: Bool = false
    }

    var title: String = "Dinlenme"
}
#endif

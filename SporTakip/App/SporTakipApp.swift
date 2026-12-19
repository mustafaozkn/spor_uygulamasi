import SwiftData
import SwiftUI

@main
struct SporTakipApp: App {
    @State private var restTimer = RestTimer()
    private let container: ModelContainer

    init() {
        AppSettings.registerDefaults()
        do {
            // Veriler cihazda kalıcı olarak (SQLite) saklanır; internet gerekmez.
            container = try ModelContainer(for: Schema(AppSchema.models))
        } catch {
            fatalError("Veritabanı açılamadı: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(restTimer)
        }
        .modelContainer(container)
    }
}

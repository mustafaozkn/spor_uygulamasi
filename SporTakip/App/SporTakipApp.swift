import SwiftData
import SwiftUI

@main
struct SporTakipApp: App {
    @State private var restTimer: RestTimer
    private let container: ModelContainer

    init() {
        AppSettings.registerDefaults()
        // Uygulama kapatılıp açılsa bile süren dinlenme sayacı geri yüklenir
        _restTimer = State(initialValue: RestTimer())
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

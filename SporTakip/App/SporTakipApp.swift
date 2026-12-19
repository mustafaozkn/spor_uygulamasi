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
            #if DEBUG
            if DemoMode.isActive {
                // Ekran görüntüsü demo modu: bellek içi örnek veri, gerçek veriye dokunmaz
                let c = try ModelContainer(for: Schema(AppSchema.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
                MainActor.assumeIsolated { DemoData.seed(c.mainContext) }
                container = c
                return
            }
            #endif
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

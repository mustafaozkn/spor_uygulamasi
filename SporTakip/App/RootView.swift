import SwiftData
import SwiftUI

enum AppTab: Hashable { case workout, activity, history, progress, programs }

struct RootView: View {
    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.system.rawValue
    @State private var tab: AppTab = .workout
    @Environment(\.modelContext) private var context
    @State private var saveErrors = SaveErrorCenter.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $tab) {
            HomeView(selectedTab: $tab)
                .tabItem { Label("Antrenman", systemImage: "figure.strengthtraining.traditional") }
                .tag(AppTab.workout)
            ActivityDayView()
                .tabItem { Label("Aktivite", systemImage: "flame") }
                .tag(AppTab.activity)
            HistoryView()
                .tabItem { Label("Geçmiş", systemImage: "calendar") }
                .tag(AppTab.history)
            ProgressScreen()
                .tabItem { Label("İlerleme", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppTab.progress)
            ProgramsView()
                .tabItem { Label("Programlar", systemImage: "list.bullet.rectangle") }
                .tag(AppTab.programs)
        }
        .preferredColorScheme((AppTheme(rawValue: themeRaw) ?? .system).colorScheme)
        .alert("Kaydedilemedi", isPresented: Binding(get: { saveErrors.message != nil },
                                                      set: { if !$0 { saveErrors.message = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(saveErrors.message ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            // Uygulama açıldığında Apple Health (izin verildiyse) son 14 gün için yenilenir
            if phase == .active { Task { await HealthKitService.shared.sync(context: context, days: 14) } }
        }
        .task {
            #if DEBUG
            if SmokeTest.runRequested(context: context) { return }
            #endif
            ActivityService.profile(context)
            await HealthKitService.shared.sync(context: context, days: 14)
        }
    }
}

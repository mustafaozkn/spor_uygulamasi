import SwiftData
import SwiftUI

enum AppTab: Hashable { case workout, history, progress, programs, settings }

struct RootView: View {
    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.system.rawValue
    @State private var tab: AppTab = .workout
    @Environment(\.modelContext) private var context

    var body: some View {
        TabView(selection: $tab) {
            HomeView(selectedTab: $tab)
                .tabItem { Label("Antrenman", systemImage: "figure.strengthtraining.traditional") }
                .tag(AppTab.workout)
            HistoryView()
                .tabItem { Label("Geçmiş", systemImage: "calendar") }
                .tag(AppTab.history)
            ProgressScreen()
                .tabItem { Label("İlerleme", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppTab.progress)
            ProgramsView()
                .tabItem { Label("Programlar", systemImage: "list.bullet.rectangle") }
                .tag(AppTab.programs)
            SettingsView()
                .tabItem { Label("Ayarlar", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
        .preferredColorScheme((AppTheme(rawValue: themeRaw) ?? .system).colorScheme)
        #if DEBUG
        .task {
            if SmokeTest.isRequested { SmokeTest.run(context: context) }
        }
        #endif
    }
}

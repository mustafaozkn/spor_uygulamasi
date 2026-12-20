import SwiftData
import SwiftUI

enum AppTab: Hashable { case workout, activity, history, progress, programs }

struct RootView: View {
    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.system.rawValue
    @State private var tab: AppTab = .workout
    @Environment(\.modelContext) private var context
    @State private var saveErrors = SaveErrorCenter.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(RestTimer.self) private var restTimer
    @State private var demoOverlay: DemoScreen?
    @State private var demoSession: WorkoutSession?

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
            if phase == .active {
                restTimer.appBecameActive()
                Task { await HealthKitService.shared.sync(context: context, days: 14) }
            }
        }
        .sheet(item: $demoOverlay) { screen in demoView(screen) }
        .fullScreenCover(item: $demoSession) { s in
            WorkoutSessionView(session: s, isLive: true) {}
        }
        .task {
            #if DEBUG
            if SmokeTest.runRequested(context: context) { return }
            if let screen = DemoMode.screen { startDemo(screen); return }
            #endif
            ActivityService.profile(context)
            await HealthKitService.shared.sync(context: context, days: 14)
        }
    }

    // MARK: Demo (ekran görüntüleri)

    @ViewBuilder
    private func demoView(_ screen: DemoScreen) -> some View {
        switch screen {
        case .report: NavigationStack { WeeklyReportView() }
        case .stats: NavigationStack { ActivityStatsView() }
        case .exercise: NavigationStack { ExerciseDetailView(exerciseId: "leg_press") }
        case .profile: ProfileView()
        case .addActivity: AddActivityView(day: .now, kind: .volleyball, editing: nil)
        default: EmptyView()
        }
    }

    private func startDemo(_ screen: DemoScreen) {
        #if DEBUG
        switch screen {
        case .home: tab = .workout
        case .activity: tab = .activity
        case .history: tab = .history
        case .progress: tab = .progress
        case .programs: tab = .programs
        case .workout: demoSession = DemoData.liveSession(context)
        case .report, .stats, .exercise:
            tab = .activity
            demoOverlay = screen
        case .profile, .addActivity:
            tab = .activity
            demoOverlay = screen
        }
        #endif
    }
}

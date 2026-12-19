import SwiftData
import SwiftUI

struct HomeView: View {
    @Binding var selectedTab: AppTab
    @Environment(\.modelContext) private var context
    @Environment(RestTimer.self) private var restTimer
    @Query(sort: \Program.updatedAt, order: .reverse) private var programs: [Program]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]

    @State private var presentedSession: WorkoutSession?
    @State private var finishedSession: WorkoutSession?
    @State private var summarySession: WorkoutSession?
    @State private var conflictDay: WorkoutDay?
    @State private var conflictFreeWorkout = false
    @State private var showImport = false
    @State private var showRoutineBuilder = false
    @State private var errorMessage: String?
    @State private var showSettings = false

    /// Ana program yalnızca spor salonu programlarından seçilir; ev rutinleri rotasyonu etkilemez.
    private var activeProgram: Program? {
        programs.first { $0.isActive && !$0.isArchived && !$0.isHomeRoutine } ?? programs.first { !$0.isArchived && !$0.isHomeRoutine }
    }
    private var homeRoutines: [Program] { programs.filter { $0.isHomeRoutine && !$0.isArchived } }
    private var activeSession: WorkoutSession? { sessions.first { !$0.isFinished } }
    private var finished: [WorkoutSession] { sessions.filter(\.isFinished) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let s = activeSession { resumeCard(s) }
                    if let program = activeProgram {
                        programCard(program)
                    } else {
                        noProgramCard
                    }
                    homeRoutinesCard
                    weekCard
                    Button {
                        requestStart(day: nil)
                    } label: {
                        Label("Serbest antrenman başlat", systemImage: "plus.circle")
                    }
                    .buttonStyle(.secondary)
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Antrenman")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Ayarlar")
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView(showsDone: true) }
            .fullScreenCover(item: $presentedSession, onDismiss: {
                if let f = finishedSession { summarySession = f; finishedSession = nil }
            }) { session in
                WorkoutSessionView(session: session, isLive: true) { finishedSession = session }
            }
            .sheet(item: $summarySession) { s in WorkoutSummaryView(session: s) }
            .sheet(isPresented: $showImport) { ImportProgramView(target: nil) }
            .sheet(isPresented: $showRoutineBuilder) { RoutineBuilderView() }
            .confirmationDialog("Devam eden bir antrenman var", isPresented: Binding(
                get: { conflictDay != nil || conflictFreeWorkout },
                set: { if !$0 { conflictDay = nil; conflictFreeWorkout = false } }), titleVisibility: .visible) {
                Button("Devam eden antrenmana dön") { presentedSession = activeSession; clearConflict() }
                Button("Onu bitir, yenisini başlat") {
                    if let s = activeSession { WorkoutService(context: context).finish(s) }
                    startNow(day: conflictDay); clearConflict()
                }
                Button("Onu sil, yenisini başlat", role: .destructive) {
                    if let s = activeSession { WorkoutService(context: context).discard(s) }
                    startNow(day: conflictDay); clearConflict()
                }
                Button("Vazgeç", role: .cancel) { clearConflict() }
            }
            .alert("Hata", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("Tamam", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
        }
    }

    // MARK: Kartlar

    private func resumeCard(_ s: WorkoutSession) -> some View {
        Card {
            HStack {
                Label("Devam eden antrenman", systemImage: "bolt.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Color.accentColor)
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(Metrics.clockText(Int(ctx.date.timeIntervalSince(s.startedAt))))
                        .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Text(s.dayName).font(.title2.weight(.bold))
            let total = s.exercises.reduce(0) { $0 + $1.workingCount }
            let done = s.exercises.reduce(0) { $0 + $1.completedCount }
            ProgressView(value: Double(done), total: Double(max(total, 1)))
            Text("\(done)/\(total) çalışma seti tamamlandı").font(.footnote).foregroundStyle(.secondary)
            if restTimer.isRunning {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Label("Dinlenme: \(Metrics.clockText(restTimer.remaining(at: ctx.date)))", systemImage: "timer")
                        .font(.footnote.monospacedDigit())
                }
            }
            Button("Devam et") { presentedSession = s }.buttonStyle(.primary)
        }
    }

    private func programCard(_ program: Program) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 2) {
                Text(program.name).font(.headline)
                HStack(spacing: 6) {
                    if let v = program.currentVersion { Pill(text: "v\(v.declaredVersion)", color: .secondary) }
                    if let t = program.daysPerWeekText { Text(t).font(.caption).foregroundStyle(.secondary) }
                }
            }
            if let next = program.nextDay {
                Divider()
                Text("SIRADAKİ").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Text(next.name).font(.largeTitle.weight(.bold))
                Text(next.sortedExercises.map(\.name).joined(separator: " · "))
                    .font(.footnote).foregroundStyle(.secondary).lineLimit(3)
                Button {
                    requestStart(day: next)
                } label: {
                    Label("\(next.name) başlat", systemImage: "play.fill")
                }
                .buttonStyle(.primary)

                let others = program.days.filter { $0.dayId != next.dayId }
                if !others.isEmpty {
                    Text("Başka bir gün").font(.caption).foregroundStyle(.secondary).padding(.top, 4)
                    HStack(spacing: 10) {
                        ForEach(others) { day in
                            Button(day.dayId) { requestStart(day: day) }
                                .buttonStyle(.secondary)
                                .accessibilityLabel("\(day.name) başlat")
                        }
                    }
                }
            } else {
                Text("Bu programda antrenman günü yok.").foregroundStyle(.secondary)
            }
        }
    }

    private var noProgramCard: some View {
        Card {
            EmptyStateView(systemImage: "doc.badge.plus", title: "Henüz program yok",
                           message: "ChatGPT'nin hazırladığı programı JSON olarak içe aktar ya da örnek programla başla.")
            Button { showImport = true } label: { Label("JSON programı içe aktar", systemImage: "square.and.arrow.down") }
                .buttonStyle(.primary)
            Button {
                do { try SampleProgram.install(context: context) } catch { errorMessage = error.localizedDescription }
            } label: { Label("Örnek programı yükle", systemImage: "sparkles") }
            .buttonStyle(.secondary)
        }
    }

    /// Ev rutinleri (core, esneme, hareketlilik). Ana A-B-C rotasyonundan bağımsızdır.
    private var homeRoutinesCard: some View {
        Card {
            HStack {
                Label("Ev rutinleri", systemImage: "house.fill").font(.headline)
                Spacer()
                Button { showRoutineBuilder = true } label: { Label("Rutin oluştur", systemImage: "plus") }
                    .font(.subheadline.weight(.semibold))
            }
            if homeRoutines.isEmpty {
                Text("Core, esneme ve hareketlilik rutinlerini burada oluşturabilirsin. Ana programının sırasını etkilemezler.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                ForEach(homeRoutines) { routine in
                    ForEach(routine.days) { day in
                        Button { requestStart(day: day) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(routine.days.count > 1 ? "\(routine.name) – \(day.name)" : routine.name)
                                        .font(.body.weight(.semibold)).foregroundStyle(.primary)
                                    Text("\(RoutineType(rawValue: routine.routineType)?.title ?? "Rutin") · \(day.exercises.count) hareket")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Color.accentColor)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var weekCard: some View {
        let weekStart = CalendarHelper.startOfWeek(.now)
        let thisWeek = finished.filter { $0.startedAt >= weekStart }
        let gym = thisWeek.filter { !$0.isHome }
        let sets = gym.reduce(0) { $0 + $1.completedWorkingSets.count }
        return Card {
            Text("Bu hafta").font(.headline)
            HStack(spacing: 10) {
                StatTile(title: "Antrenman", value: "\(gym.count)")
                if thisWeek.count > gym.count { StatTile(title: "Ev", value: "\(thisWeek.count - gym.count)") }
                StatTile(title: "Set", value: "\(sets)")
                StatTile(title: "Son", value: finished.first.map { Fmt.relative($0.startedAt) } ?? "–")
            }
        }
    }

    // MARK: Başlatma

    private func requestStart(day: WorkoutDay?) {
        if activeSession != nil {
            if let day { conflictDay = day } else { conflictFreeWorkout = true }
            return
        }
        startNow(day: day)
    }

    private func startNow(day: WorkoutDay?) {
        let service = WorkoutService(context: context)
        restTimer.skip()
        presentedSession = day.map { service.start(day: $0) } ?? service.startEmpty()
    }

    private func clearConflict() { conflictDay = nil; conflictFreeWorkout = false }
}

enum SampleProgram {
    enum SampleError: LocalizedError {
        case missing
        var errorDescription: String? { "Örnek program dosyası bulunamadı." }
    }
    static func install(context: ModelContext) throws {
        guard let url = Bundle.main.url(forResource: "sample_program", withExtension: "json"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { throw SampleError.missing }
        let result = ProgramSchema.validate(text: text)
        guard let draft = result.draft else {
            throw ImportError.saveFailed(result.errors.map(\.description).joined(separator: "\n"))
        }
        let importer = ProgramImporter(context: context)
        let mode: ImportMode = importer.program(withProgramId: draft.programId).map { .update(programUID: $0.uid) } ?? .createNew
        try importer.apply(draft: draft, sourceJSON: text, mode: mode, activate: true)
    }
}

import SwiftData
import SwiftUI

enum HistoryGrouping: String, CaseIterable, Identifiable {
    case day, week, month
    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: return "Gün"
        case .week: return "Hafta"
        case .month: return "Ay"
        }
    }
}

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @State private var grouping: HistoryGrouping = .week
    @State private var toDelete: WorkoutSession?
    @State private var exportItem: ExportItem?

    private struct HistoryGroup: Identifiable {
        var id: Date
        var title: String
        var sessions: [WorkoutSession]
    }

    private var groups: [HistoryGroup] {
        let cal = CalendarHelper.calendar
        let finished = sessions.filter(\.isFinished)
        let dict = Dictionary(grouping: finished) { s -> Date in
            switch grouping {
            case .day: return cal.startOfDay(for: s.startedAt)
            case .week: return CalendarHelper.startOfWeek(s.startedAt)
            case .month: return CalendarHelper.startOfMonth(s.startedAt)
            }
        }
        return dict.keys.sorted(by: >).map { key in
            let title: String
            switch grouping {
            case .day: title = Fmt.day(key)
            case .week: title = Fmt.week(key)
            case .month: title = Fmt.month(key)
            }
            return HistoryGroup(id: key, title: title, sessions: dict[key]!.sorted { $0.startedAt > $1.startedAt })
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Gruplama", selection: $grouping) {
                        ForEach(HistoryGrouping.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                if groups.isEmpty {
                    EmptyStateView(systemImage: "calendar", title: "Henüz antrenman yok", message: "Tamamladığın antrenmanlar burada görünecek.")
                        .listRowBackground(Color.clear)
                }
                ForEach(groups) { g in
                    Section {
                        if grouping != .day { summaryRow(g.sessions) }
                        ForEach(g.sessions) { s in
                            NavigationLink(value: s) { row(s) }
                                .contextMenu {
                                    Section("Dışa aktar") {
                                        ForEach(SessionExporter.Format.allCases) { f in
                                            Button { exportItem = SessionExporter.item(s, format: f, context: context) } label: {
                                                Label(f.title, systemImage: f.systemImage)
                                            }
                                        }
                                    }
                                }
                                .swipeActions(edge: .leading) {
                                    Button { exportItem = SessionExporter.item(s, format: .chatgpt, context: context) } label: {
                                        Label("Dışa aktar", systemImage: "square.and.arrow.up")
                                    }
                                    .tint(.blue)
                                }
                                .swipeActions {
                                    Button(role: .destructive) { toDelete = s } label: { Label("Sil", systemImage: "trash") }
                                }
                        }
                    } header: {
                        Text(g.title)
                    }
                }
            }
            .navigationTitle("Geçmiş")
            .navigationDestination(for: WorkoutSession.self) { SessionDetailView(session: $0) }
            .sheet(item: $exportItem) { ExportSheet(title: $0.title, text: $0.text, fileName: $0.fileName, header: $0.header) }
            .alert("Antrenman silinsin mi?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })) {
                Button("Sil", role: .destructive) {
                    if let s = toDelete { context.delete(s); Persistence.save(context) }
                    toDelete = nil
                }
                Button("Vazgeç", role: .cancel) { toDelete = nil }
            } message: { Text("Bu antrenmanın bütün set kayıtları kalıcı olarak silinir.") }
        }
    }

    private func summaryRow(_ list: [WorkoutSession]) -> some View {
        let sets = list.reduce(0) { $0 + $1.completedWorkingSets.count }
        let reps = list.reduce(0) { $0 + $1.totalReps }
        let volume = list.reduce(0) { $0 + $1.totalVolume }
        let avgDuration = list.isEmpty ? 0 : list.reduce(0) { $0 + $1.duration } / Double(list.count)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                StatTile(title: "Antrenman", value: "\(list.count)")
                StatTile(title: "Set", value: "\(sets)")
                StatTile(title: "Tekrar", value: "\(reps)")
                StatTile(title: "Hacim", value: Fmt.volume(volume))
            }
            Text("Ortalama süre: \(Metrics.durationText(avgDuration))").font(.caption).foregroundStyle(.secondary)
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
    }

    private func row(_ s: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(s.dayName).font(.headline)
                if s.isHome { Pill(text: "Ev") }
                Spacer()
                Text(Fmt.short(s.startedAt)).font(.subheadline).foregroundStyle(.secondary)
            }
            Text("\(Fmt.time(s.startedAt))–\(s.endedAt.map(Fmt.time) ?? "") · \(Metrics.durationText(s.duration)) · \(s.completedWorkingSets.count) set · \(Fmt.volume(s.totalVolume))")
                .font(.caption).foregroundStyle(.secondary)
            Text(s.sortedExercises.map(\.name).joined(separator: ", "))
                .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(.vertical, 2)
    }
}

struct SessionDetailView: View {
    @Bindable var session: WorkoutSession
    @Environment(\.modelContext) private var context
    @State private var editing = false
    @State private var exportItem: ExportItem?

    var body: some View {
        List {
            Section {
                LabeledContent("Tarih", value: Fmt.day(session.startedAt))
                LabeledContent("Saat", value: "\(Fmt.time(session.startedAt)) – \(session.endedAt.map(Fmt.time) ?? "devam ediyor")")
                LabeledContent("Süre", value: Metrics.durationText(session.duration))
                LabeledContent("Çalışma seti", value: "\(session.completedWorkingSets.count)")
                LabeledContent("Toplam tekrar", value: "\(session.totalReps)")
                LabeledContent("Hacim", value: Fmt.volume(session.totalVolume))
                if !session.programName.isEmpty {
                    LabeledContent("Program", value: "\(session.programName)\(session.programVersion.map { " (v\($0))" } ?? "")")
                }
            }
            Section("Plan") { PlanAdherenceView(session: session) }
            Section("Süre dağılımı") { TimingBreakdownView(timing: session.timing) }
            ForEach(session.sortedExercises) { se in
                Section {
                    if se.completedWorkingSets.isEmpty && se.skippedSets > 0 {
                        Text("Yapılmadı (\(se.skippedSets) set atlandı)").font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(se.sortedSets.filter(\.isCompleted)) { set in
                        HStack {
                            Text(set.kind == .warmup ? "Isınma" : "Set").foregroundStyle(set.kind == .warmup ? .orange : .secondary)
                                .frame(width: 60, alignment: .leading)
                            Text(Fmt.setText(set)).monospacedDigit()
                            Spacer()
                            if let d = set.measuredDuration {
                                Text(Metrics.durationText(d)).font(.caption2).foregroundStyle(.secondary).monospacedDigit()
                            }
                            if let r = Fmt.rir(set.rir) { Text(r).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                } header: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(se.name).font(.headline).foregroundStyle(.primary)
                        Text("Hedef \(se.targetText)").font(.caption)
                        if !se.equipmentSnapshot.isEmpty { Text(se.equipmentSnapshot).font(.caption2).foregroundStyle(.secondary) }
                        if let o = se.replacedExerciseId { Text("Yerine: \(o)").font(.caption2).foregroundStyle(.secondary) }
                    }
                    .textCase(nil)
                }
            }
            if !session.notes.isEmpty {
                Section("Not") { Text(session.notes) }
            }
        }
        .navigationTitle(session.dayName)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $exportItem) { ExportSheet(title: $0.title, text: $0.text, fileName: $0.fileName, header: $0.header) }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                SessionExportMenu(session: session, item: $exportItem)
            }
            ToolbarItem(placement: .primaryAction) {
                NavigationLink {
                    WorkoutSessionView(session: session, isLive: false)
                        // Düzenlenen antrenmanın enerji kaydı yeniden hesaplanır (elle düzeltilmiş kcal korunur)
                        .onDisappear { ActivityService(context: context).syncWorkout(session) }
                } label: { Text("Düzenle") }
            }
        }
    }
}

/// Tek antrenman dışa aktarma menüsü (ChatGPT metni, JSON, CSV)
struct SessionExportMenu: View {
    var session: WorkoutSession
    @Binding var item: ExportItem?
    @Environment(\.modelContext) private var context

    var body: some View {
        Menu {
            ForEach(SessionExporter.Format.allCases) { f in
                Button { item = SessionExporter.item(session, format: f, context: context) } label: {
                    Label(f.title, systemImage: f.systemImage)
                }
            }
        } label: {
            Label("Dışa aktar", systemImage: "square.and.arrow.up")
        }
        .accessibilityIdentifier("sessionExportMenu")
    }
}

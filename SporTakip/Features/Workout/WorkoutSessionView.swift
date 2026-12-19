import SwiftData
import SwiftUI

/// Hangi set alanına odaklanıldığı (klavye araç çubuğundaki +/- butonları için).
struct SetField: Hashable {
    enum Kind: Hashable { case weight, reps, rir }
    var setUID: UUID
    var kind: Kind
}

/// Canlı antrenman ekranı. `isLive == false` iken geçmiş bir antrenmanı düzenlemek için kullanılır.
struct WorkoutSessionView: View {
    @Bindable var session: WorkoutSession
    var isLive: Bool
    var onFinish: (() -> Void)? = nil

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(RestTimer.self) private var restTimer
    @AppStorage(SettingsKey.keepScreenAwake) private var keepScreenAwake = true

    @FocusState private var focus: SetField?
    @State private var showFinishDialog = false
    @State private var showDiscardConfirm = false
    @State private var showReorder = false
    @State private var showAddExercise = false
    @State private var replaceTarget: SessionExercise?
    @State private var notesTarget: SessionExercise?

    private var service: WorkoutService { WorkoutService(context: context) }

    var body: some View {
        Group {
            if isLive {
                NavigationStack { content }
            } else {
                content
            }
        }
        .onAppear { if isLive && keepScreenAwake { UIApplication.shared.isIdleTimerDisabled = true } }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var content: some View {
        List {
            Section { header }
            ForEach(session.sortedExercises) { se in
                ExerciseSection(exercise: se, isLive: isLive, focus: $focus,
                                onReplace: { replaceTarget = se },
                                onNotes: { notesTarget = se },
                                onReorder: { showReorder = true },
                                onSetCompleted: { set in setCompleted(set, in: se) })
            }
            Section {
                Button { showAddExercise = true } label: {
                    Label("Hareket ekle", systemImage: "plus")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                if session.exercises.count > 1 {
                    Button { showReorder = true } label: {
                        Label("Hareket sırasını değiştir", systemImage: "arrow.up.arrow.down")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
            }
            Section("Notlar") {
                TextField("Antrenman notu", text: $session.notes, axis: .vertical)
                    .lineLimit(1...4)
            }
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(session.dayName)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if isLive && (restTimer.isRunning || restTimer.justFinished) {
                RestTimerBar().padding(.horizontal).padding(.bottom, 6)
            }
        }
        .toolbar { toolbarContent }
        .sheet(isPresented: $showReorder) { ReorderExercisesView(session: session) }
        .sheet(isPresented: $showAddExercise) {
            ExercisePickerView(title: "Hareket ekle", suggestedIds: []) { ex in
                service.addExercise(ex, to: session)
            }
        }
        .sheet(item: $replaceTarget) { se in
            ExercisePickerView(title: "Alternatifle değiştir", suggestedIds: se.alternatives, excludeId: se.exerciseId) { ex in
                service.replace(se, with: ex)
            }
        }
        .sheet(item: $notesTarget) { se in ExerciseNotesView(exercise: se) }
        .confirmationDialog("Antrenmanı bitir", isPresented: $showFinishDialog, titleVisibility: .visible) {
            Button("Bitir ve kaydet") { finish() }
            Button("Antrenmanı iptal et (kaydetme)", role: .destructive) { showDiscardConfirm = true }
            Button("Devam et", role: .cancel) {}
        } message: {
            let remaining = session.exercises.flatMap(\.sets).filter { !$0.isCompleted }.count
            Text(remaining > 0 ? "\(remaining) set tamamlanmadı. Boş setler kaydedilmeyecek." : "Bütün setler tamamlandı.")
        }
        .alert("Antrenman silinsin mi?", isPresented: $showDiscardConfirm) {
            Button("Sil", role: .destructive) {
                restTimer.skip()
                service.discard(session)
                dismiss()
            }
            Button("Vazgeç", role: .cancel) {}
        } message: { Text("Bu antrenmanın bütün set kayıtları silinecek.") }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if isLive {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: { Image(systemName: "chevron.down").font(.headline) }
                    .accessibilityLabel("Küçült")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Bitir") { focus = nil; showFinishDialog = true }
                    .font(.headline)
            }
        }
        ToolbarItemGroup(placement: .keyboard) { keyboardBar }
    }

    // MARK: Başlık

    @ViewBuilder
    private var header: some View {
        if isLive {
            VStack(alignment: .leading, spacing: 10) {
                if !session.programName.isEmpty {
                    Text(session.programName).font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        StatTile(title: "Süre", value: Metrics.clockText(Int(ctx.date.timeIntervalSince(session.startedAt))), systemImage: "clock")
                    }
                    StatTile(title: "Set", value: "\(session.completedWorkingSets.count)/\(session.exercises.reduce(0) { $0 + $1.workingCount })")
                    StatTile(title: "Hacim", value: WeightFormat.volume(session.totalVolume))
                }
                Text("Başlangıç: \(Fmt.time(session.startedAt))").font(.caption).foregroundStyle(.secondary)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        } else {
            DatePicker("Başlangıç", selection: $session.startedAt)
            DatePicker("Bitiş", selection: Binding(get: { session.endedAt ?? session.startedAt },
                                                   set: { session.endedAt = max($0, session.startedAt) }))
            TextField("Antrenman adı", text: $session.dayName)
            LabeledContent("Süre", value: Metrics.durationText(session.duration))
        }
    }

    // MARK: Klavye araç çubuğu: hızlı +/- girişi

    @ViewBuilder
    private var keyboardBar: some View {
        if let f = focus, let set = findSet(f.setUID) {
            switch f.kind {
            case .weight:
                Button("−\(WeightFormat.string(increment(for: set)))") { set.weight = max(0, (set.weight ?? 0) - increment(for: set)) }
                Button("+\(WeightFormat.string(increment(for: set)))") { set.weight = (set.weight ?? 0) + increment(for: set) }
            case .reps:
                Button("−1") { set.reps = max(0, (set.reps ?? 0) - 1) }
                Button("+1") { set.reps = (set.reps ?? 0) + 1 }
            case .rir:
                Button("−1") { set.rir = max(0, (set.rir ?? 0) - 1) }
                Button("+1") { set.rir = (set.rir ?? 0) + 1 }
            }
        }
        Spacer()
        Button("Sonraki") { focusNext() }
        Button("Bitti") { focus = nil }.fontWeight(.semibold)
    }

    private func increment(for set: SetEntry) -> Double {
        AppSettings.increment(for: set.exercise?.equipment ?? .other)
    }

    private func findSet(_ uid: UUID) -> SetEntry? {
        session.exercises.lazy.flatMap(\.sets).first { $0.uid == uid }
    }

    /// Odaklanmış alandan sonraki alana geç: kg → tekrar → sonraki setin kg'si
    private func focusNext() {
        guard let f = focus else { return }
        let ordered = session.sortedExercises.flatMap(\.sortedSets)
        switch f.kind {
        case .weight: focus = SetField(setUID: f.setUID, kind: .reps)
        case .reps, .rir:
            if let i = ordered.firstIndex(where: { $0.uid == f.setUID }), i + 1 < ordered.count {
                focus = SetField(setUID: ordered[i + 1].uid, kind: .weight)
            } else {
                focus = nil
            }
        }
    }

    // MARK: Eylemler

    private func setCompleted(_ set: SetEntry, in se: SessionExercise) {
        guard isLive, AppSettings.autoStartRest else { return }
        let allDone = session.exercises.flatMap(\.sets).allSatisfy(\.isCompleted)
        guard !allDone else { restTimer.skip(); return }
        let seconds = set.kind == .warmup ? min(se.restSeconds, AppSettings.warmupRestSeconds) : se.restSeconds
        // Sıradaki set hangi harekette?
        let nextLabel: String = {
            if se.sets.contains(where: { !$0.isCompleted }) { return se.name }
            let later = session.sortedExercises.first { $0.order > se.order && $0.sets.contains { !$0.isCompleted } }
            return later?.name ?? se.name
        }()
        restTimer.start(seconds: seconds, label: nextLabel)
    }

    private func finish() {
        focus = nil
        restTimer.skip()
        service.finish(session)
        onFinish?()
        dismiss()
    }
}

// MARK: - Hareket bölümü

struct ExerciseSection: View {
    @Bindable var exercise: SessionExercise
    var isLive: Bool
    var focus: FocusState<SetField?>.Binding
    var onReplace: () -> Void
    var onNotes: () -> Void
    var onReorder: () -> Void
    var onSetCompleted: (SetEntry) -> Void

    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.showRIR) private var showRIR = true
    @State private var previous: SessionExercise?
    @State private var loadedFor: String?
    @State private var appliedSuggestion = false
    @State private var showDeleteConfirm = false

    private var service: WorkoutService { WorkoutService(context: context) }

    var body: some View {
        Section {
            ForEach(exercise.sortedSets) { set in
                SetRowView(set: set, setNumber: number(for: set), previous: HistoryService.previousSet(for: set, in: previous),
                           repsMin: exercise.repsMin, repsMax: exercise.repsMax, showRIR: showRIR, focus: focus) { completedSet in
                    onSetCompleted(completedSet)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) { service.delete(set) } label: { Label("Sil", systemImage: "trash") }
                }
                .swipeActions(edge: .leading) {
                    Button { service.toggleKind(set) } label: {
                        Label(set.kind == .warmup ? "Çalışma" : "Isınma", systemImage: "flame")
                    }
                    .tint(.orange)
                }
                .contextMenu {
                    Button { service.toggleKind(set) } label: {
                        Label(set.kind == .warmup ? "Çalışma seti yap" : "Isınma seti yap", systemImage: "flame")
                    }
                    Button(role: .destructive) { service.delete(set) } label: { Label("Seti sil", systemImage: "trash") }
                }
            }
            HStack(spacing: 10) {
                Button { service.addSet(to: exercise, kind: .working) } label: {
                    Label("Set", systemImage: "plus")
                }
                .buttonStyle(.secondary)
                Button { service.addSet(to: exercise, kind: .warmup) } label: {
                    Label("Isınma", systemImage: "flame")
                }
                .buttonStyle(.secondary)
            }
            .listRowSeparator(.hidden)
        } header: {
            header
        }
        .task(id: exercise.exerciseId) { loadPrevious() }
    }

    private func number(for set: SetEntry) -> String {
        if set.kind == .warmup { return "I" }
        let working = exercise.sortedSets.filter { $0.kind == .working }
        return "\((working.firstIndex { $0.uid == set.uid } ?? 0) + 1)"
    }

    private func loadPrevious() {
        let s = exercise.session
        previous = HistoryService.lastPerformance(of: exercise.exerciseId, context, excluding: s?.uid,
                                                  before: isLive ? nil : s?.startedAt)
        loadedFor = exercise.exerciseId
        appliedSuggestion = false
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.primary)
                        .textCase(nil)
                    if let original = exercise.replacedExerciseId {
                        Text("Değiştirildi (orijinal: \(original))").font(.caption2).foregroundStyle(.secondary).textCase(nil)
                    }
                }
                Spacer()
                Menu {
                    Button { onReplace() } label: { Label("Alternatifle değiştir", systemImage: "arrow.triangle.swap") }
                    Button { service.move(exercise, by: -1) } label: { Label("Yukarı taşı", systemImage: "arrow.up") }
                    Button { service.move(exercise, by: 1) } label: { Label("Aşağı taşı", systemImage: "arrow.down") }
                    Button { onReorder() } label: { Label("Sırayı düzenle", systemImage: "list.number") }
                    Button { onNotes() } label: { Label("Not / hedef düzenle", systemImage: "square.and.pencil") }
                    Divider()
                    Button(role: .destructive) { showDeleteConfirm = true } label: { Label("Hareketi kaldır", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Hareket seçenekleri")
            }
            Text(targetLine)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .textCase(nil)
            if let previous { previousLine(previous) }
            if isLive { suggestion }
            if !exercise.notes.isEmpty {
                Text(exercise.notes).font(.caption).foregroundStyle(.secondary).textCase(nil)
            }
            columnHeader
        }
        .padding(.top, 8)
        .textCase(nil)
        .alert("Hareket kaldırılsın mı?", isPresented: $showDeleteConfirm) {
            Button("Kaldır", role: .destructive) { service.delete(exercise) }
            Button("Vazgeç", role: .cancel) {}
        } message: { Text("\(exercise.name) ve setleri bu antrenmandan kaldırılacak.") }
    }

    private var targetLine: String {
        var parts = ["\(exercise.plannedSets) × \(exercise.repsText) tekrar", "Dinlenme \(Metrics.clockText(exercise.restSeconds))"]
        if let rir = exercise.targetRIR { parts.append("Hedef \(WeightFormat.string(rir)) RIR") }
        return parts.joined(separator: " · ")
    }

    private func previousLine(_ p: SessionExercise) -> some View {
        let working = p.sortedSets.filter { $0.kind == .working && $0.isCompleted }
        let weights = Set(working.compactMap(\.weight))
        let text: String
        if weights.count == 1, let w = weights.first {
            text = "\(WeightFormat.string(w)) kg × " + working.compactMap { $0.reps.map(String.init) }.joined(separator: ", ")
        } else {
            text = working.map(Fmt.setText).joined(separator: ", ")
        }
        let date = p.session.map { Fmt.relative($0.startedAt) } ?? ""
        return Label("Önceki (\(date)): \(text)", systemImage: "clock.arrow.circlepath")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .textCase(nil)
    }

    @ViewBuilder
    private var suggestion: some View {
        let advice = HistoryService.progressionAdvice(for: exercise, previous: previous)
        switch advice.kind {
        case .increaseWeight(_, let to):
            HStack(spacing: 8) {
                Image(systemName: "arrow.up.circle.fill").foregroundStyle(.green).font(.title3)
                Text(advice.message).font(.footnote).foregroundStyle(.primary).textCase(nil)
                Spacer(minLength: 4)
                Button(appliedSuggestion ? "Uygulandı" : "Uygula") {
                    service.applyWeight(to, to: exercise)
                    appliedSuggestion = true
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(appliedSuggestion)
                .textCase(nil)
            }
            .padding(10)
            .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        case .increaseDifficulty, .belowRange:
            Label(advice.message, systemImage: "lightbulb").font(.footnote).foregroundStyle(.secondary).textCase(nil)
        case .keepWeight:
            Label(advice.message, systemImage: "target").font(.footnote).foregroundStyle(.secondary).textCase(nil)
        case .noHistory:
            EmptyView()
        }
    }

    private var columnHeader: some View {
        HStack(spacing: SetRowLayout.spacing) {
            Text("SET").frame(width: SetRowLayout.set)
            Text("ÖNCEKİ").frame(maxWidth: .infinity, alignment: .leading)
            Text("KG").frame(width: SetRowLayout.weight)
            Text("TEKRAR").frame(width: SetRowLayout.reps)
            if showRIR { Text("RIR").frame(width: SetRowLayout.rir) }
            Image(systemName: "checkmark").frame(width: SetRowLayout.check)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .font(.caption2.weight(.bold))
        .foregroundStyle(.secondary)
        .padding(.top, 6)
    }
}

// MARK: - Set satırı

enum SetRowLayout {
    static let spacing: CGFloat = 6
    static let set: CGFloat = 26
    static let weight: CGFloat = 62
    static let reps: CGFloat = 52
    static let rir: CGFloat = 38
    static let check: CGFloat = 44
}

struct SetRowView: View {
    @Bindable var set: SetEntry
    var setNumber: String
    var previous: SetEntry?
    var repsMin: Int
    var repsMax: Int
    var showRIR: Bool
    var focus: FocusState<SetField?>.Binding
    var onCompleted: (SetEntry) -> Void

    @Environment(\.modelContext) private var context
    @State private var weightText = ""
    @State private var repsText = ""
    @State private var rirText = ""

    var body: some View {
        HStack(spacing: SetRowLayout.spacing) {
            Text(setNumber)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(set.kind == .warmup ? Color.orange : Color.primary)
                .frame(width: SetRowLayout.set)
            Button {
                if let previous { set.weight = previous.weight; set.reps = previous.reps; syncFromModel() }
            } label: {
                Text(previous.map(Fmt.setText) ?? "–")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(previous.map { "Önceki: \(Fmt.setText($0)). Kopyalamak için dokun" } ?? "Önceki yok")

            field($weightText, placeholder: previous?.weight.map(WeightFormat.string) ?? "kg", kind: .weight, width: SetRowLayout.weight, keyboard: .decimalPad)
            field($repsText, placeholder: previous?.reps.map(String.init) ?? (set.kind == .warmup ? "–" : "\(repsMin)-\(repsMax)"),
                  kind: .reps, width: SetRowLayout.reps, keyboard: .numberPad)
            if showRIR {
                field($rirText, placeholder: "–", kind: .rir, width: SetRowLayout.rir, keyboard: .decimalPad)
            }
            Button(action: toggleCompleted) {
                Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 30))
                    .foregroundStyle(set.isCompleted ? Color.green : Color.secondary)
                    .frame(width: SetRowLayout.check, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(set.isCompleted ? "Tamamlandı, geri almak için dokun" : "Seti tamamla")
        }
        .listRowBackground(set.isCompleted ? Color.green.opacity(0.12) : Color(.secondarySystemGroupedBackground))
        .onAppear(perform: syncFromModel)
        .onChange(of: set.weight) { _, new in if WeightFormat.parse(weightText) != new { weightText = new.map(WeightFormat.string) ?? "" } }
        .onChange(of: set.reps) { _, new in if Int(repsText) != new { repsText = new.map(String.init) ?? "" } }
        .onChange(of: set.rir) { _, new in if WeightFormat.parse(rirText) != new { rirText = new.map(WeightFormat.string) ?? "" } }
        .onChange(of: weightText) { _, new in
            let v = WeightFormat.parse(new)
            if v != set.weight { set.weight = v }
        }
        .onChange(of: repsText) { _, new in
            let v = Int(new.trimmingCharacters(in: .whitespaces))
            if v != set.reps { set.reps = v }
        }
        .onChange(of: rirText) { _, new in
            let v = WeightFormat.parse(new)
            if v != set.rir { set.rir = v }
        }
    }

    private func field(_ text: Binding<String>, placeholder: String, kind: SetField.Kind, width: CGFloat, keyboard: UIKeyboardType) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .font(.body.weight(.semibold).monospacedDigit())
            .frame(width: width, height: 44)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
            .focused(focus, equals: SetField(setUID: set.uid, kind: kind))
    }

    private func syncFromModel() {
        weightText = set.weight.map(WeightFormat.string) ?? ""
        repsText = set.reps.map(String.init) ?? ""
        rirText = set.rir.map(WeightFormat.string) ?? ""
    }

    private func toggleCompleted() {
        let service = WorkoutService(context: context)
        if set.isCompleted {
            service.uncomplete(set)
            return
        }
        if service.complete(set, previous: previous) {
            syncFromModel()
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            if focus.wrappedValue?.setUID == set.uid { focus.wrappedValue = nil }
            onCompleted(set)
        } else {
            // Tekrar girilmemişse tekrar alanına odaklan
            focus.wrappedValue = SetField(setUID: set.uid, kind: .reps)
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }
}

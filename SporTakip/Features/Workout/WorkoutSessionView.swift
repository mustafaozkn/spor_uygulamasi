import SwiftData
import SwiftUI

/// Hangi set alanına odaklanıldığı (klavye araç çubuğundaki +/- butonları için).
struct SetField: Hashable {
    enum Kind: Hashable { case weight, reps, rir, left, right, duration }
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
    @State private var profileTarget: SessionExercise?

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
                                onProfile: { profileTarget = se },
                                onSetCompleted: { set in setCompleted(set, in: se) },
                                onSetStarted: { _ in if isLive { restTimer.skip() } })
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
        .listSectionSpacing(.compact)
        .environment(\.defaultMinListRowHeight, 32)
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
            ExercisePickerView(title: "Alternatifle değiştir", suggestedIds: se.alternatives, excludeId: se.exerciseId,
                               muscleGroup: se.muscleGroup) { ex in
                service.replace(se, with: ex)
            }
        }
        .sheet(item: $notesTarget) { se in ExerciseNotesView(exercise: se) }
        .sheet(item: $profileTarget) { se in
            ExerciseProfileView(exerciseId: se.exerciseId, fallbackName: se.name) { ex in
                // Canlı antrenmanda yeni ayarlar bu kayda da yansır
                if isLive {
                    for e in session.exercises where e.exerciseId == ex.exerciseId {
                        e.loadModeRaw = ex.loadModeRaw
                        e.equipmentSnapshot = ex.equipmentSnapshot
                    }
                    Persistence.save(context, "Ekipman ayarı")
                }
            }
        }
        .confirmationDialog("Antrenmanı bitir", isPresented: $showFinishDialog, titleVisibility: .visible) {
            Button("Bitir ve kaydet") { finish() }
            Button("Antrenmanı iptal et (kaydetme)", role: .destructive) { showDiscardConfirm = true }
            Button("Devam et", role: .cancel) {}
        } message: {
            let remaining = session.exercises.flatMap(\.sets).filter { !$0.isCompleted }.count
            Text(remaining > 0 ? "\(remaining) set tamamlanmadı. Girilmemiş setler kaydedilmez, plan karşılaştırmasında atlanan set olarak görünür." : "Bütün setler tamamlandı.")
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
            VStack(alignment: .leading, spacing: 6) {
                if !session.programName.isEmpty {
                    Text(session.programName).font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        CompactStat(title: "Süre", value: Metrics.clockText(Int(ctx.date.timeIntervalSince(session.startedAt))),
                                    detail: Fmt.time(session.startedAt))
                    }
                    CompactStat(title: "Set", value: "\(session.completedWorkingSets.count)/\(session.exercises.reduce(0) { $0 + $1.workingCount })")
                    CompactStat(title: "Hacim", value: Fmt.volume(session.totalVolume))
                }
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
                weightButtons(for: set)
            case .reps:
                Button("−1") { set.reps = max(0, (set.reps ?? 0) - 1) }
                Button("+1") { set.reps = (set.reps ?? 0) + 1 }
            case .left:
                Button("−1") { set.repsLeft = max(0, (set.repsLeft ?? 0) - 1) }
                Button("+1") { set.repsLeft = (set.repsLeft ?? 0) + 1 }
            case .right:
                Button("−1") { set.repsRight = max(0, (set.repsRight ?? 0) - 1) }
                Button("+1") { set.repsRight = (set.repsRight ?? 0) + 1 }
            case .duration:
                Button("−5 sn") { set.durationSeconds = max(0, (set.durationSeconds ?? 0) - 5) }
                Button("+5 sn") { set.durationSeconds = (set.durationSeconds ?? 0) + 5 }
            case .rir:
                Button("−1") { set.rir = max(0, (set.rir ?? 0) - 1) }
                Button("+1") { set.rir = (set.rir ?? 0) + 1 }
            }
        }
        Spacer()
        Button("Sonraki") { focusNext() }
        Button("Bitti") { focus = nil }.fontWeight(.semibold)
    }

    /// Kullanılabilir ağırlık listesi varsa bir önceki/sonraki ağırlığa, yoksa artış adımı kadar
    @ViewBuilder
    private func weightButtons(for set: SetEntry) -> some View {
        let opts = options(for: set)
        let step: String? = opts.available.isEmpty ? Fmt.num(opts.step) : nil
        Button(step.map { "−\($0)" } ?? "◀︎ Önceki") {
            set.weight = opts.next(below: set.weight ?? 0) ?? 0
        }
        Button(step.map { "+\($0)" } ?? "Sonraki ▶︎") {
            if let n = opts.next(above: set.weight ?? 0) { set.weight = n }
        }
    }

    /// Hareketin kullanılabilir ağırlıkları (ekipman profili) veya artış adımı
    private func options(for set: SetEntry) -> WeightOptions {
        let eq = set.exercise?.equipment ?? .other
        if let id = set.exercise?.exerciseId, let ex = HistoryService.exercise(id, context) { return ex.weightOptions }
        return WeightOptions(available: [], step: AppSettings.increment(for: eq))
    }

    private func findSet(_ uid: UUID) -> SetEntry? {
        session.exercises.lazy.flatMap(\.sets).first { $0.uid == uid }
    }

    /// Odaklanmış alandan sonraki alana geç: ağırlık → tekrar (sol → sağ / süre) → sonraki setin ilk alanı
    private func focusNext() {
        guard let f = focus, let set = findSet(f.setUID), let se = set.exercise else { return }
        let ordered = session.sortedExercises.flatMap(\.sortedSets)
        let fields = SetRowView.fieldOrder(for: se)
        if let i = fields.firstIndex(of: f.kind), i + 1 < fields.count, fields[i + 1] != .rir {
            focus = SetField(setUID: f.setUID, kind: fields[i + 1])
            return
        }
        if let i = ordered.firstIndex(where: { $0.uid == f.setUID }), i + 1 < ordered.count {
            let next = ordered[i + 1]
            focus = SetField(setUID: next.uid, kind: next.exercise.map { SetRowView.fieldOrder(for: $0).first ?? .reps } ?? .reps)
        } else {
            focus = nil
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
    var onProfile: () -> Void
    var onSetCompleted: (SetEntry) -> Void
    var onSetStarted: (SetEntry) -> Void

    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.showRIR) private var showRIR = true
    @AppStorage(SettingsKey.trackSetStart) private var trackSetStart = false
    @AppStorage(SettingsKey.weightUnit) private var unitRaw = WeightUnit.kg.rawValue
    @State private var previous: SessionExercise?
    @State private var advice: ProgressionSuggestion?
    @State private var appliedSuggestion = false
    @State private var showReasons = false
    @State private var showDeleteConfirm = false

    private var service: WorkoutService { WorkoutService(context: context) }

    var body: some View {
        Section {
            header
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 10, leading: 14, bottom: 2, trailing: 8))
            ForEach(exercise.sortedSets) { set in
                SetRowView(set: set, setNumber: number(for: set), previous: HistoryService.previousSet(for: set, in: previous),
                           showRIR: showRIR, allowStart: isLive && trackSetStart, focus: focus,
                           onCompleted: { completedSet in onSetCompleted(completedSet) },
                           onStarted: { started in onSetStarted(started) })
                .listRowInsets(EdgeInsets(top: 3, leading: 14, bottom: 3, trailing: 8))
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
            HStack(spacing: 8) {
                Button { service.addSet(to: exercise, kind: .working) } label: {
                    Label("Set ekle", systemImage: "plus")
                }
                .buttonStyle(.compact)
                Button { service.addSet(to: exercise, kind: .warmup) } label: {
                    Label("Isınma", systemImage: "flame")
                }
                .buttonStyle(.compact)
            }
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 14, bottom: 8, trailing: 14))
        }
        .task(id: "\(exercise.exerciseId)-\(unitRaw)") { loadPrevious() }
    }

    private func number(for set: SetEntry) -> String {
        if set.kind == .warmup { return "I" }
        let working = exercise.sortedSets.filter { $0.kind == .working }
        return "\((working.firstIndex { $0.uid == set.uid } ?? 0) + 1)"
    }

    private func loadPrevious() {
        let s = exercise.session
        let before = isLive ? nil : s?.startedAt
        previous = HistoryService.lastPerformance(of: exercise.exerciseId, context, excluding: s?.uid, before: before)
        advice = isLive ? HistoryService.suggestion(for: exercise, context, before: before) : nil
        appliedSuggestion = false
        showReasons = false
    }

    /// Koltuk ayarı: canlı antrenmanda katalogdaki güncel ayar, geçmişte kayıttaki kopya
    private var setupLine: String? {
        if isLive, let ex = HistoryService.exercise(exercise.exerciseId, context) {
            let s = ex.equipmentSnapshot
            return s.isEmpty ? nil : s
        }
        return exercise.equipmentSnapshot.isEmpty ? nil : exercise.equipmentSnapshot
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 10) {
                ExerciseThumbnail(exerciseId: exercise.exerciseId, name: exercise.name, muscleGroup: exercise.muscleGroup,
                                  equipment: exercise.equipmentRaw, size: 36)
                    .onTapGesture { onProfile() }
                VStack(alignment: .leading, spacing: 1) {
                    Text(exercise.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Text(targetLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if let original = exercise.replacedExerciseId {
                        Text("Yerine: \(ExerciseCatalog.entry(original)?.nameTR ?? original)").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Menu {
                    Button { onReplace() } label: { Label("Alternatifle değiştir", systemImage: "arrow.triangle.swap") }
                    Button { onProfile() } label: { Label("Ekipman ayarları", systemImage: "slider.horizontal.3") }
                    Button { service.move(exercise, by: -1) } label: { Label("Yukarı taşı", systemImage: "arrow.up") }
                    Button { service.move(exercise, by: 1) } label: { Label("Aşağı taşı", systemImage: "arrow.down") }
                    Button { onReorder() } label: { Label("Sırayı düzenle", systemImage: "list.number") }
                    Button { onNotes() } label: { Label("Not / hedef düzenle", systemImage: "square.and.pencil") }
                    Divider()
                    Button(role: .destructive) { showDeleteConfirm = true } label: { Label("Hareketi kaldır", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 40, height: 40)
                }
                .accessibilityLabel("Hareket seçenekleri")
            }
            if let setupLine {
                Label(setupLine, systemImage: "slider.horizontal.3")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let previous { previousLine(previous) }
            if isLive, let advice { suggestionCard(advice) }
            if !exercise.notes.isEmpty {
                Text(exercise.notes).font(.caption).foregroundStyle(.secondary).textCase(nil)
            }
            columnHeader
        }
        .alert("Hareket kaldırılsın mı?", isPresented: $showDeleteConfirm) {
            Button("Kaldır", role: .destructive) { service.delete(exercise) }
            Button("Vazgeç", role: .cancel) {}
        } message: { Text("\(exercise.name) ve setleri bu antrenmandan kaldırılacak.") }
    }

    private var targetLine: String {
        var parts = [exercise.targetText, "Dinlenme \(Metrics.clockText(exercise.restSeconds))"]
        if let rir = exercise.targetRIR { parts.append("Hedef \(WeightFormat.string(rir)) RIR") }
        if let tw = exercise.targetWeight { parts.append("Hedef \(Fmt.weight(tw))") }
        return parts.joined(separator: " · ")
    }

    private func previousLine(_ p: SessionExercise) -> some View {
        let working = p.sortedSets.filter { $0.kind == .working && $0.isCompleted }
        let weights = Set(working.compactMap(\.weight))
        let text: String
        if weights.count == 1, let w = weights.first, p.tracking == .reps, !p.perSide {
            text = "\(Fmt.weight(w)) × " + working.compactMap { $0.reps.map(String.init) }.joined(separator: ", ")
        } else {
            text = working.map(Fmt.setText).joined(separator: ", ")
        }
        let date = p.session.map { Fmt.relative($0.startedAt) } ?? ""
        return Label("Önceki (\(date)): \(text)", systemImage: "clock.arrow.circlepath")
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
    }

    private func style(for d: ProgressionSuggestion.Decision) -> (String, Color) {
        switch d {
        case .increase: return ("arrow.up.circle.fill", .green)
        case .decrease: return ("arrow.down.circle.fill", .orange)
        case .hold: return ("equal.circle.fill", .blue)
        case .noData: return ("lightbulb", .secondary)
        }
    }

    /// Öneri kartı: karar, başlık, isteğe bağlı gerekçeler ve onaylı uygulama
    @ViewBuilder
    private func suggestionCard(_ a: ProgressionSuggestion) -> some View {
        let icon = style(for: a.decision).0
        let color = style(for: a.decision).1
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: icon).foregroundStyle(color).font(.subheadline)
                Text(a.headline).font(.caption).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 2)
                if !a.reasons.isEmpty {
                    Button { withAnimation { showReasons.toggle() } } label: {
                        Image(systemName: showReasons ? "chevron.up.circle" : "info.circle")
                            .font(.subheadline)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(color == .secondary ? Color.accentColor : color)
                    .accessibilityLabel(showReasons ? "Gerekçeyi gizle" : "Neden?")
                }
                if a.hasWeightChange, let w = a.suggestedWeight {
                    Button(appliedSuggestion ? "Uygulandı" : "Uygula") {
                        service.applyWeight(w, to: exercise)
                        appliedSuggestion = true
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(color)
                    .disabled(appliedSuggestion)
                    .accessibilityHint("Önerilen \(Fmt.weight(w)) ağırlığı tamamlanmamış çalışma setlerine yazar")
                }
            }
            if showReasons {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(a.reasons, id: \.self) { r in
                        Text("• \(r)").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(color.opacity(a.decision == .noData ? 0.06 : 0.12), in: RoundedRectangle(cornerRadius: 10))
    }

    private var columnHeader: some View {
        HStack(spacing: SetRowLayout.spacing) {
            Text("SET").frame(width: SetRowLayout.set)
            Text("ÖNCEKİ").frame(maxWidth: .infinity, alignment: .leading)
            if SetRowView.showsWeight(exercise) {
                Text(Fmt.unit.symbol.uppercased(with: Locale(identifier: "tr_TR"))).frame(width: SetRowLayout.weight)
            }
            if exercise.tracking == .time {
                Text("SÜRE").frame(width: SetRowLayout.reps)
            } else if exercise.perSide {
                Text("SOL").frame(width: SetRowLayout.side)
                Text("SAĞ").frame(width: SetRowLayout.side)
            } else {
                Text("TEKRAR").frame(width: SetRowLayout.reps)
            }
            if showRIR { Text("RIR").frame(width: SetRowLayout.rir) }
            Image(systemName: "checkmark").frame(width: SetRowLayout.check)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .font(.caption2.weight(.bold))
        .foregroundStyle(.secondary)
        .padding(.top, 4)
    }
}

// MARK: - Set satırı

enum SetRowLayout {
    static let spacing: CGFloat = 6
    static let set: CGFloat = 22
    static let weight: CGFloat = 68
    static let reps: CGFloat = 50
    static let side: CGFloat = 40
    static let rir: CGFloat = 36
    static let check: CGFloat = 36
    /// Giriş alanı yüksekliği (dokunma alanı satır yüksekliğiyle birlikte ~44 pt)
    static let field: CGFloat = 36
}

struct SetRowView: View {
    @Bindable var set: SetEntry
    var setNumber: String
    var previous: SetEntry?
    var showRIR: Bool
    /// Ayarlarda "Set başlangıcını kaydet" açıksa set numarasına dokunarak set başlatılır
    var allowStart: Bool
    var focus: FocusState<SetField?>.Binding
    var onCompleted: (SetEntry) -> Void
    var onStarted: (SetEntry) -> Void

    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.weightUnit) private var unitRaw = WeightUnit.kg.rawValue
    @State private var weightText = ""
    @State private var repsText = ""
    @State private var leftText = ""
    @State private var rightText = ""
    @State private var durationText = ""
    @State private var rirText = ""
    @State private var hint: String?

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .kg }
    private var tracking: TrackingType { self.set.exercise?.tracking ?? .reps }
    private var perSide: Bool { self.set.exercise?.perSide ?? false }

    /// Süre bazlı ve ağırlık gerektirmeyen hareketlerde ağırlık sütunu gizlenir
    static func showsWeight(_ se: SessionExercise) -> Bool {
        se.tracking == .reps || WorkoutService.requiresWeight(se.equipment)
    }

    /// Klavyede "Sonraki" ile gezilecek alanlar
    static func fieldOrder(for se: SessionExercise) -> [SetField.Kind] {
        var out: [SetField.Kind] = []
        if showsWeight(se) { out.append(.weight) }
        if se.tracking == .time { out.append(.duration) }
        else if se.perSide { out += [.left, .right] }
        else { out.append(.reps) }
        out.append(.rir)
        return out
    }

    // Gövde, derleyicinin tip denetimini hızlı yapabilmesi için parçalara ayrıldı.
    var body: some View {
        textToModelSync
            .listRowBackground(rowBackground)
            .onAppear(perform: syncFromModel)
            .onChange(of: unitRaw) { _, _ in syncFromModel() }
    }

    private var rowBackground: Color {
        if set.isCompleted { return Color.green.opacity(0.12) }
        if set.startedAt != nil { return Color.accentColor.opacity(0.10) }
        return Color(.secondarySystemGroupedBackground)
    }

    private var rowContent: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: SetRowLayout.spacing) {
                setNumberCell
                previousCell
                inputFields
                checkButton
            }
            if let hint {
                Text(hint).font(.caption).foregroundStyle(.red).padding(.leading, SetRowLayout.set + SetRowLayout.spacing)
            }
        }
    }

    private var previousCell: some View {
        Button(action: copyPrevious) {
            Text(previous.map(Fmt.setText) ?? "–")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(previous.map { "Önceki: \(Fmt.setText($0)). Kopyalamak için dokun" } ?? "Önceki yok")
    }

    @ViewBuilder
    private var inputFields: some View {
        if let se = self.set.exercise, Self.showsWeight(se) {
            field($weightText, placeholder: previous?.weight.map(Fmt.num) ?? unit.symbol, kind: .weight,
                  width: SetRowLayout.weight, keyboard: .decimalPad)
        }
        if tracking == .time {
            field($durationText, placeholder: durationPlaceholder, kind: .duration, width: SetRowLayout.reps, keyboard: .numberPad)
        } else if perSide {
            field($leftText, placeholder: previous?.repsLeft.map(String.init) ?? "S", kind: .left, width: SetRowLayout.side, keyboard: .numberPad)
            field($rightText, placeholder: previous?.repsRight.map(String.init) ?? "S", kind: .right, width: SetRowLayout.side, keyboard: .numberPad)
        } else {
            field($repsText, placeholder: previous?.reps.map(String.init) ?? repsPlaceholder,
                  kind: .reps, width: SetRowLayout.reps, keyboard: .numberPad)
        }
        if showRIR {
            field($rirText, placeholder: "–", kind: .rir, width: SetRowLayout.rir, keyboard: .decimalPad)
        }
    }

    private var checkButton: some View {
        Button(action: toggleCompleted) {
            Image(systemName: self.set.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 26))
                .foregroundStyle(self.set.isCompleted ? Color.green : Color.secondary)
                .frame(width: SetRowLayout.check, height: SetRowLayout.field + 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(self.set.isCompleted ? "Tamamlandı, geri almak için dokun" : "Seti tamamla")
    }

    /// Model → metin (ör. klavye ± tuşları, önceki değeri kopyalama)
    private var modelToTextSync: some View {
        rowContent
            .onChange(of: self.set.weight) { _, new in
                if !Self.same(UnitFormat.parseToKg(weightText, unit: unit), new) { weightText = new.map(Fmt.num) ?? "" }
            }
            .onChange(of: self.set.reps) { _, new in if Int(repsText) != new { repsText = new.map(String.init) ?? "" } }
            .onChange(of: self.set.repsLeft) { _, new in if Int(leftText) != new { leftText = new.map(String.init) ?? "" } }
            .onChange(of: self.set.repsRight) { _, new in if Int(rightText) != new { rightText = new.map(String.init) ?? "" } }
            .onChange(of: self.set.durationSeconds) { _, new in if Int(durationText) != new { durationText = new.map(String.init) ?? "" } }
            .onChange(of: self.set.rir) { _, new in if WeightFormat.parse(rirText) != new { rirText = new.map(WeightFormat.string) ?? "" } }
    }

    /// Metin → model (kullanıcı girişi; birim kg'a çevrilir)
    private var textToModelSync: some View {
        modelToTextSync
            .onChange(of: weightText) { _, new in applyWeight(new) }
            .onChange(of: repsText) { _, new in applyInt(new, to: \.reps) }
            .onChange(of: leftText) { _, new in applyInt(new, to: \.repsLeft) }
            .onChange(of: rightText) { _, new in applyInt(new, to: \.repsRight) }
            .onChange(of: durationText) { _, new in applyInt(new, to: \.durationSeconds) }
            .onChange(of: rirText) { _, new in
                let v = WeightFormat.parse(new)
                if v != self.set.rir { self.set.rir = v }
            }
    }

    private func applyWeight(_ text: String) {
        let v = UnitFormat.parseToKg(text, unit: unit)
        if !Self.same(v, set.weight) { set.weight = v }
        hint = nil
    }

    private func applyInt(_ text: String, to keyPath: ReferenceWritableKeyPath<SetEntry, Int?>) {
        let v = Int(text.trimmingCharacters(in: .whitespaces))
        if v != set[keyPath: keyPath] { set[keyPath: keyPath] = v }
        hint = nil
    }

    static func same(_ a: Double?, _ b: Double?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case let (x?, y?): return abs(x - y) < 0.0005
        default: return false
        }
    }

    private var repsPlaceholder: String {
        guard set.kind == .working, let se = set.exercise else { return "–" }
        return se.repsText
    }

    private var durationPlaceholder: String {
        guard let se = set.exercise else { return "sn" }
        if let a = se.durationMin { return se.durationMax.map { $0 != a ? "\(a)-\($0)" : "\(a)" } ?? "\(a)" }
        return "sn"
    }

    /// Set numarası; set başlatma açıksa dokunulabilir ve geçen süreyi gösterir
    @ViewBuilder
    private var setNumberCell: some View {
        let label = Text(setNumber)
            .font(.subheadline.weight(.bold).monospacedDigit())
            .foregroundStyle(set.kind == .warmup ? Color.orange : Color.primary)
        if allowStart && !set.isCompleted {
            Button {
                let service = WorkoutService(context: context)
                if set.startedAt == nil {
                    service.startSet(set)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onStarted(set)
                } else {
                    service.cancelStart(set)
                }
            } label: {
                VStack(spacing: 0) {
                    label
                    if let start = set.startedAt {
                        Text(timerInterval: start...Date.distantFuture, countsDown: false)
                            .font(.system(size: 9).monospacedDigit())
                            .foregroundStyle(Color.accentColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                    } else {
                        Image(systemName: "play.fill").font(.system(size: 8)).foregroundStyle(Color.accentColor)
                    }
                }
                .frame(width: SetRowLayout.set, height: SetRowLayout.field)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(set.startedAt == nil ? "Set \(setNumber), başlatmak için dokun" : "Set \(setNumber) sürüyor, başlangıcı iptal etmek için dokun")
        } else {
            label.frame(width: SetRowLayout.set)
        }
    }

    private func field(_ text: Binding<String>, placeholder: String, kind: SetField.Kind, width: CGFloat, keyboard: UIKeyboardType) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .font(.callout.weight(.semibold).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: width, height: SetRowLayout.field)
            .background(fieldBackground(kind), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                if focus.wrappedValue == SetField(setUID: set.uid, kind: kind) {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: 1.5)
                }
            }
            .focused(focus, equals: SetField(setUID: set.uid, kind: kind))
    }

    private func fieldBackground(_ kind: SetField.Kind) -> Color {
        set.isCompleted ? Color(.systemBackground).opacity(0.6) : Color(.tertiarySystemFill)
    }

    private func syncFromModel() {
        weightText = set.weight.map(Fmt.num) ?? ""
        repsText = set.reps.map(String.init) ?? ""
        leftText = set.repsLeft.map(String.init) ?? ""
        rightText = set.repsRight.map(String.init) ?? ""
        durationText = set.durationSeconds.map(String.init) ?? ""
        rirText = set.rir.map(WeightFormat.string) ?? ""
    }

    /// Önceki setin değerlerini kopyalar (yalnızca kullanıcı dokununca)
    private func copyPrevious() {
        guard let previous, !set.isCompleted else { return }
        set.weight = previous.weight
        if tracking == .time {
            set.durationSeconds = previous.durationSeconds
        } else if perSide {
            set.repsLeft = previous.repsLeft ?? previous.reps
            set.repsRight = previous.repsRight ?? previous.reps
        } else {
            set.reps = previous.reps
        }
        syncFromModel()
    }

    private func toggleCompleted() {
        let service = WorkoutService(context: context)
        if set.isCompleted {
            service.uncomplete(set)
            return
        }
        let result = service.complete(set)
        if result == .completed {
            hint = nil
            syncFromModel()
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            if focus.wrappedValue?.setUID == set.uid { focus.wrappedValue = nil }
            onCompleted(set)
        } else {
            // Eksik alanı göster ve oraya odaklan; değer kullanıcı yerine doldurulmaz
            hint = result.message
            let kind: SetField.Kind
            switch result {
            case .needsWeight: kind = .weight
            case .needsDuration: kind = .duration
            case .needsBothSides: kind = (set.repsLeft ?? 0) > 0 ? .right : .left
            default: kind = .reps
            }
            focus.wrappedValue = SetField(setUID: set.uid, kind: kind)
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }
}

import SwiftData
import SwiftUI

// MARK: - Dinlenme sayacı çubuğu

struct RestTimerBar: View {
    @Environment(RestTimer.self) private var timer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            VStack(spacing: 10) {
                if timer.isRunning {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Dinlenme").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Text(timer.label).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Text(Metrics.clockText(timer.remaining(at: ctx.date)))
                            .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText(countsDown: true))
                    }
                    ProgressView(value: timer.progress(at: ctx.date))
                        .tint(Color.accentColor)
                    HStack(spacing: 10) {
                        Button { timer.adjust(by: -15) } label: { Text("−15 sn") }
                            .buttonStyle(.secondary)
                        Button { timer.adjust(by: 15) } label: { Text("+15 sn") }
                            .buttonStyle(.secondary)
                        Button { timer.skip() } label: { Label("Atla", systemImage: "forward.fill") }
                            .buttonStyle(.primary)
                    }
                } else {
                    Label("Dinlenme bitti – sıradaki sete geç!", systemImage: "bell.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        }
    }
}

// MARK: - Hareket sırası

struct ReorderExercisesView: View {
    @Bindable var session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(session.sortedExercises) { se in
                    HStack {
                        Text(se.name)
                        Spacer()
                        Text("\(se.completedCount)/\(se.workingCount)").foregroundStyle(.secondary).monospacedDigit()
                    }
                    .frame(minHeight: 44)
                }
                .onMove { from, to in WorkoutService(context: context).reorder(session, from: from, to: to) }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Hareket sırası")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Tamam") { dismiss() } } }
        }
    }
}

// MARK: - Hareket seçici (ekleme / alternatifle değiştirme)

struct ExercisePickerView: View {
    var title: String
    var suggestedIds: [String]
    var excludeId: String? = nil
    /// Değiştirilen hareketin kas grubu (benzer hareket önerileri için)
    var muscleGroup: String = ""
    var onPick: (Exercise) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var showNew = false

    private var ownIds: Set<String> { Set(exercises.map(\.exerciseId)) }

    private var suggested: [Exercise] {
        suggestedIds.compactMap { id in exercises.first { $0.exerciseId == id } }.filter { $0.exerciseId != excludeId }
    }

    /// Değiştirme ekranında: kütüphaneden aynı kalıp / aynı kas grubundaki hareketler.
    private var similar: [CatalogExercise] {
        guard let excludeId else { return [] }
        let skip = Set(suggestedIds + [excludeId])
        return ExerciseCatalog.similar(toId: excludeId, muscleGroup: muscleGroup, limit: 12).filter { !skip.contains($0.id) }
    }

    private var filtered: [Exercise] {
        let base = exercises.filter { $0.exerciseId != excludeId }
        guard !search.isEmpty else { return base }
        let scored: [(Exercise, Int)] = base.map { ex -> (Exercise, Int) in
            (ex, ExerciseSearch.matches(query: search, name: ex.name, exerciseId: ex.exerciseId, muscleGroup: ex.muscleGroup))
        }
        return scored.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.map { $0.0 }
    }

    private var library: [CatalogExercise] {
        let own = ownIds
        return ExerciseCatalog.search(search).filter { !own.contains($0.id) && $0.id != excludeId }
    }

    var body: some View {
        NavigationStack {
            List {
                if !suggested.isEmpty && search.isEmpty {
                    Section("Programdaki alternatifler") {
                        ForEach(suggested) { ex in row(ex) }
                    }
                }
                if !similar.isEmpty && search.isEmpty {
                    Section {
                        ForEach(similar) { e in catalogRow(e) }
                    } header: {
                        Text("Benzer hareketler")
                    } footer: {
                        Text("Aynı hareket kalıbı ve kas grubundan, kütüphaneden önerilir.")
                    }
                }
                Section(search.isEmpty ? "Hareketlerim" : "Hareketlerim – sonuçlar") {
                    ForEach(filtered) { ex in row(ex) }
                    if filtered.isEmpty { Text("Eşleşen hareketin yok").foregroundStyle(.secondary) }
                }
                Section {
                    ForEach(library) { e in catalogRow(e) }
                    Button { showNew = true } label: { Label("Yeni hareket oluştur", systemImage: "plus.circle") }
                } header: {
                    Text(search.isEmpty ? "Hareket kütüphanesi (\(library.count))" : "Kütüphane – sonuçlar")
                } footer: {
                    Text("Türkçe ya da İngilizce yazabilirsin: \"barfiks\", \"lat çekiş\", \"göğüs dambıl\", \"leg curl\"…")
                }
            }
            .searchable(text: $search, prompt: "Ara: Türkçe veya İngilizce")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } } }
            .sheet(isPresented: $showNew) {
                NewExerciseView(initialName: search) { ex in
                    onPick(ex)
                    dismiss()
                }
            }
        }
    }

    private func row(_ ex: Exercise) -> some View {
        Button {
            onPick(ex)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                ExerciseThumbnail(exerciseId: ex.exerciseId, name: ex.name, muscleGroup: ex.muscleGroup,
                                  equipment: ex.equipmentRaw, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ex.name).foregroundStyle(.primary)
                    Text(subtitle(trName: ExerciseCatalog.entry(ex.exerciseId)?.nameTR, name: ex.name,
                                  muscle: ex.muscleGroup, equipment: ex.equipment))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            .frame(minHeight: 44, alignment: .leading)
        }
    }

    private func catalogRow(_ e: CatalogExercise) -> some View {
        Button {
            let ex = WorkoutService(context: context).exercise(fromCatalog: e)
            onPick(ex)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                ExerciseThumbnail(exerciseId: e.id, name: e.nameEN, muscleGroup: e.muscleGroup,
                                  equipment: e.equipment.rawValue, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.nameTR).foregroundStyle(.primary)
                    Text(subtitle(trName: e.nameEN, name: e.nameTR, muscle: e.muscleGroup, equipment: e.equipment))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "plus.circle").foregroundStyle(.tint)
            }
            .frame(minHeight: 44, alignment: .leading)
        }
    }

    private func subtitle(trName: String?, name: String, muscle: String, equipment: Equipment) -> String {
        var parts: [String] = []
        if let trName, trName != name { parts.append(trName) }
        parts.append(MuscleNames.display(muscle))
        parts.append(equipment.displayName)
        return parts.joined(separator: " · ")
    }
}

struct NewExerciseView: View {
    var initialName: String = ""
    var onCreate: (Exercise) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var muscle = ""
    @State private var equipment: Equipment = .machine

    var body: some View {
        NavigationStack {
            Form {
                TextField("Hareket adı", text: $name)
                TextField("Kas grubu (ör. Chest)", text: $muscle)
                Picker("Ekipman", selection: $equipment) {
                    ForEach(Equipment.allCases) { Text($0.displayName).tag($0) }
                }
                Section {
                    Text("Kimlik: \(WorkoutService.slug(name).isEmpty ? "–" : WorkoutService.slug(name))")
                        .font(.caption).foregroundStyle(.secondary)
                } footer: {
                    Text("Aynı hareketin dambıl/makine/barbell varyasyonları ayrı hareket olarak tutulur; adında ekipmanı belirtmen önerilir.")
                }
            }
            .navigationTitle("Yeni hareket")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { if name.isEmpty { name = initialName } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ekle") {
                        let ex = WorkoutService(context: context).createCustomExercise(
                            name: name.trimmingCharacters(in: .whitespaces), muscleGroup: muscle, equipment: equipment)
                        dismiss()
                        onCreate(ex)
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Hareket hedefi / notu düzenleme

struct ExerciseNotesView: View {
    @Bindable var exercise: SessionExercise
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Hedef") {
                    Stepper("Set: \(exercise.plannedSets)", value: $exercise.plannedSets, in: 1...20)
                    Stepper("Min tekrar: \(exercise.repsMin)", value: $exercise.repsMin, in: 1...100)
                    Stepper("Max tekrar: \(exercise.repsMax)", value: $exercise.repsMax, in: exercise.repsMin...100)
                    Stepper("Dinlenme: \(Metrics.clockText(exercise.restSeconds))", value: $exercise.restSeconds, in: 0...600, step: 15)
                }
                Section("Not") {
                    TextField("Koltuk ayarı, tutuş vb.", text: $exercise.notes, axis: .vertical).lineLimit(2...6)
                }
            }
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Tamam") { dismiss() } } }
        }
    }
}

// MARK: - Antrenman özeti

struct WorkoutSummaryView: View {
    var session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    struct Row: Identifiable {
        var id: UUID
        var name: String
        var best: String
        var comparison: PerformanceComparison?
        var newRecords: [String]
    }

    @State private var rows: [Row] = []
    @State private var exportItem: ExportItem?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(session.dayName).font(.title.weight(.bold))
                        Text("\(Fmt.day(session.startedAt)) · \(Fmt.time(session.startedAt))–\(session.endedAt.map(Fmt.time) ?? "")")
                            .font(.subheadline).foregroundStyle(.secondary)
                        HStack(spacing: 10) {
                            StatTile(title: "Süre", value: Metrics.durationText(session.duration))
                            StatTile(title: "Set", value: "\(session.completedWorkingSets.count)")
                        }
                        HStack(spacing: 10) {
                            StatTile(title: "Tekrar", value: "\(session.totalReps)")
                            StatTile(title: "Hacim", value: Fmt.volume(session.totalVolume))
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                Section("Plan") { PlanAdherenceView(session: session) }
                Section("Süre dağılımı") { TimingBreakdownView(timing: session.timing) }
                let prs = rows.filter { !$0.newRecords.isEmpty }
                if !prs.isEmpty {
                    Section("Yeni rekorlar 🏆") {
                        ForEach(prs) { r in
                            VStack(alignment: .leading) {
                                Text(r.name).font(.headline)
                                Text(r.newRecords.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("Önceki antrenmana göre") {
                    ForEach(rows) { r in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(r.name).font(.headline)
                            Text("En iyi set: \(r.best)").font(.subheadline)
                            if let c = r.comparison {
                                HStack(spacing: 12) {
                                    delta("Hacim", c.volumeDelta, text: Fmt.signedWeight(c.volumeDelta))
                                    delta("Tekrar", Double(c.repsDelta), text: Fmt.signed(Double(c.repsDelta)))
                                    if let w = c.topWeightDelta { delta("Ağırlık", w, text: Fmt.signedWeight(w)) }
                                }
                            } else {
                                Text("İlk kayıt").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .navigationTitle("Antrenman tamamlandı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { SessionExportMenu(session: session, item: $exportItem) }
                ToolbarItem(placement: .confirmationAction) { Button("Kapat") { dismiss() } }
            }
            .sheet(item: $exportItem) { ExportSheet(title: $0.title, text: $0.text, fileName: $0.fileName, header: $0.header) }
            .onAppear(perform: compute)
        }
    }

    private func delta(_ title: String, _ value: Double, text: String) -> some View {
        let color: Color = value > 0 ? .green : (value < 0 ? .red : .secondary)
        let icon = value > 0 ? "arrow.up" : (value < 0 ? "arrow.down" : "equal")
        return Label("\(title) \(text)", systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
    }

    private func compute() {
        rows = session.sortedExercises.compactMap { (se: SessionExercise) -> Row? in
            let working = se.completedWorkingSets
            guard !working.isEmpty else { return nil }
            let best = working.max { Metrics.estimatedOneRepMax(weight: $0.weight ?? 0, reps: $0.reps ?? 0) < Metrics.estimatedOneRepMax(weight: $1.weight ?? 0, reps: $1.reps ?? 0) }
            let prev = HistoryService.lastPerformance(of: se.exerciseId, context, excluding: session.uid, before: session.startedAt)
            let comparison = prev.map { PerformanceComparison.compare(previous: $0.performedSets, current: se.performedSets) }
            // Rekor kontrolü: bu antrenmandan önceki kayıtlarla karşılaştır
            let before = HistoryService.performances(of: se.exerciseId, context, excluding: session.uid, before: session.startedAt)
            var records: [String] = []
            if !before.isEmpty {
                let old = PersonalRecords.compute(sessions: before.map { ($0.session?.startedAt ?? .distantPast, $0.performedSets) })
                let now = PersonalRecords.compute(sessions: [(session.startedAt, se.performedSets)])
                if let h = now.heaviest, h.weight > (old.heaviest?.weight ?? 0) { records.append("En ağır: \(Fmt.weight(h.weight))") }
                if let e = now.bestEstimated1RM, e.value > (old.bestEstimated1RM?.value ?? 0) + 0.01 {
                    records.append("Tahmini 1RM: \(Fmt.weight((e.value * 10).rounded() / 10))")
                }
                if let v = now.bestSessionVolume, v.value > (old.bestSessionVolume?.value ?? 0) { records.append("Hacim: \(Fmt.volume(v.value))") }
            }
            return Row(id: se.uid, name: se.name, best: best.map(Fmt.setText) ?? "–", comparison: comparison, newRecords: records)
        }
    }
}

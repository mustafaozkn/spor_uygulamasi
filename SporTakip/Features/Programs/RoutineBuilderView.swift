import SwiftData
import SwiftUI

/// Uygulama içinde ev rutini (core, esneme, hareketlilik) oluşturur. Sonuç, şemaya uygun bir
/// JSON programı olarak normal import yolundan kaydedilir (category: "home"), böylece aynı
/// doğrulama, versiyonlama ve dışa aktarma kuralları geçerlidir. Ana rotasyonu etkilemez.
struct RoutineBuilderView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    struct Item: Identifiable, Equatable {
        var id = UUID()
        var exerciseId: String = ""
        var name: String = ""
        var tracking: TrackingType = .time
        var sets = 2
        var repsMin = 10
        var repsMax = 15
        var durationMin = 30
        var durationMax = 45
        var perSide = false
        var rest = 30
    }

    @State private var name = ""
    @State private var type: RoutineType = .core
    @State private var items: [Item] = [Item()]
    @State private var errors: [String] = []
    @State private var pickTarget: UUID?

    var body: some View {
        NavigationStack {
            Form {
                Section("Rutin") {
                    TextField("Rutin adı (ör. Akşam core)", text: $name)
                    Picker("Tür", selection: $type) {
                        ForEach(RoutineType.allCases) { Text($0.title).tag($0) }
                    }
                }
                ForEach($items) { $item in
                    Section {
                        HStack {
                            TextField("Hareket adı (ör. Plank)", text: $item.name)
                            Button { pickTarget = item.id } label: { Image(systemName: "list.bullet") }
                                .accessibilityLabel("Katalogdan seç")
                        }
                        Picker("Takip", selection: $item.tracking) {
                            Text("Süre").tag(TrackingType.time)
                            Text("Tekrar").tag(TrackingType.reps)
                        }
                        .pickerStyle(.segmented)
                        Stepper("Set: \(item.sets)", value: $item.sets, in: 1...10)
                        if item.tracking == .time {
                            Stepper("En az: \(item.durationMin) sn", value: $item.durationMin, in: 5...600, step: 5)
                            Stepper("En çok: \(item.durationMax) sn", value: $item.durationMax, in: item.durationMin...900, step: 5)
                        } else {
                            Stepper("En az: \(item.repsMin) tekrar", value: $item.repsMin, in: 1...100)
                            Stepper("En çok: \(item.repsMax) tekrar", value: $item.repsMax, in: item.repsMin...150)
                        }
                        Toggle("Her taraf ayrı (sol/sağ)", isOn: $item.perSide)
                        Stepper("Dinlenme: \(item.rest) sn", value: $item.rest, in: 0...300, step: 15)
                    } header: {
                        HStack {
                            Text("Hareket \((items.firstIndex(of: item) ?? 0) + 1)")
                            Spacer()
                            if items.count > 1 {
                                Button(role: .destructive) { items.removeAll { $0.id == item.id } } label: { Image(systemName: "trash") }
                            }
                        }
                    }
                }
                Section {
                    Button { items.append(Item(tracking: items.last?.tracking ?? .time)) } label: { Label("Hareket ekle", systemImage: "plus") }
                }
                if !errors.isEmpty {
                    Section("Düzeltilmesi gerekenler") {
                        ForEach(errors, id: \.self) { Text($0).foregroundStyle(.red).font(.footnote) }
                    }
                }
            }
            .navigationTitle("Ev rutini oluştur")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Kaydet") { save() } }
            }
            .sheet(item: Binding(get: { pickTarget.map { PickToken(id: $0) } }, set: { pickTarget = $0?.id })) { token in
                ExercisePickerView(title: "Hareket seç", suggestedIds: []) { ex in
                    if let i = items.firstIndex(where: { $0.id == token.id }) {
                        items[i].exerciseId = ex.exerciseId
                        items[i].name = ex.name
                    }
                }
            }
        }
    }

    private struct PickToken: Identifiable { var id: UUID }

    /// Formdan şemaya uygun taslak üretir (testlerde de kullanılır).
    static func makeDraft(name: String, type: RoutineType, items: [Item]) -> ProgramDraft {
        let routineName = name.trimmingCharacters(in: .whitespaces)
        let base = WorkoutService.slug(routineName)
        var usedIds = Set<String>()
        var defs: [DraftExerciseDefinition] = []
        var exercises: [DraftExercise] = []
        for (i, it) in items.enumerated() {
            let n = it.name.trimmingCharacters(in: .whitespaces)
            let exId = it.exerciseId.isEmpty ? (WorkoutService.slug(n).isEmpty ? "home_exercise_\(i + 1)" : WorkoutService.slug(n)) : it.exerciseId
            var entry = "\(exId)_\(i + 1)"
            while usedIds.contains(entry) { entry += "_" }
            usedIds.insert(entry)
            let eq = Equipment.infer(fromExerciseId: exId) == .other ? Equipment.bodyweight : Equipment.infer(fromExerciseId: exId)
            if !defs.contains(where: { $0.exerciseId == exId }) {
                defs.append(DraftExerciseDefinition(exerciseId: exId, name: n, muscleGroup: type == .core ? "Core" : "",
                                                    secondaryMuscles: [], equipment: eq, equipmentExplicit: true, nameExplicit: true))
            }
            exercises.append(DraftExercise(entryId: entry, exerciseId: exId, name: n, sets: it.sets, warmupSets: 0,
                                           repsMin: it.tracking == .reps ? it.repsMin : 0,
                                           repsMax: it.tracking == .reps ? max(it.repsMin, it.repsMax) : 0,
                                           restSeconds: it.rest, targetRIR: nil, muscleGroup: type == .core ? "Core" : "",
                                           secondaryMuscles: [], equipment: eq, alternatives: [], notes: "",
                                           tracking: it.tracking, perSide: it.perSide,
                                           durationMin: it.tracking == .time ? it.durationMin : nil,
                                           durationMax: it.tracking == .time ? max(it.durationMin, it.durationMax) : nil))
        }
        return ProgramDraft(schemaVersion: ProgramSchema.currentVersion, programId: "home_\(base.isEmpty ? type.rawValue : base)",
                            programVersion: 1, name: routineName, description: "\(type.title) rutini (uygulamada oluşturuldu)",
                            daysPerWeekMin: nil, daysPerWeekMax: nil, rotation: "sequential", weightUnit: AppSettings.unit.rawValue,
                            workouts: [DraftWorkout(id: "R", name: routineName, notes: "", exercises: exercises)],
                            exerciseDefinitions: defs, category: ProgramCategory.home.rawValue, routineType: type.rawValue)
    }

    private func save() {
        var problems: [String] = []
        if name.trimmingCharacters(in: .whitespaces).isEmpty { problems.append("Rutine bir ad ver.") }
        for (i, it) in items.enumerated() where it.name.trimmingCharacters(in: .whitespaces).isEmpty {
            problems.append("Hareket \(i + 1) için ad gir.")
        }
        guard problems.isEmpty else { errors = problems; return }
        let draft = Self.makeDraft(name: name, type: type, items: items)
        do {
            // Normal import yolundan geçir: JSON'a çevir, doğrula, kaydet
            let json = try ProgramDocument(draft: draft).jsonString()
            let result = ProgramSchema.validate(text: json)
            guard let validated = result.draft, result.errors.isEmpty else {
                errors = result.errors.map(\.description)
                return
            }
            try ProgramImporter(context: context).apply(draft: validated, sourceJSON: json, mode: .createNew, activate: false)
            dismiss()
        } catch {
            errors = [error.localizedDescription]
        }
    }
}

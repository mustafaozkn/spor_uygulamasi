import PhotosUI
import SwiftData
import SwiftUI

/// Harekete özel ekipman profili: artış adımı, kullanılabilir ağırlıklar, koltuk ayarı,
/// dambıl başına / toplam ağırlık, ekipman ve form notları. exercise_id'ye bağlıdır;
/// program güncellemeleri bu ayarları değiştirmez.
struct ExerciseProfileView: View {
    var exerciseId: String
    var fallbackName: String = ""
    /// Kaydedildikten sonra çağrılır
    var onSaved: ((Exercise) -> Void)? = nil

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var exercise: Exercise?
    @State private var incrementText = ""
    @State private var useCustomIncrement = false
    @State private var weightsText = ""
    @State private var seat = ""
    @State private var loadMode: LoadMode = .total
    @State private var equipmentNotes = ""
    @State private var formNotes = ""
    @State private var rangeFrom = ""
    @State private var rangeTo = ""
    @State private var rangeStep = ""
    @State private var loaded = false
    @State private var imageData: Data?
    @State private var photoItem: PhotosPickerItem?

    private var unit: WeightUnit { AppSettings.unit }

    var body: some View {
        NavigationStack {
            Form {
                if let ex = exercise {
                    Section {
                        HStack(spacing: 16) {
                            ExerciseThumbnail(exerciseId: ex.exerciseId, size: 88, overrideImage: imageData)
                            VStack(alignment: .leading, spacing: 8) {
                                PhotosPicker(selection: $photoItem, matching: .images) {
                                    Label(imageData == nil ? "Fotoğraf ekle" : "Fotoğrafı değiştir", systemImage: "photo")
                                }
                                if imageData != nil {
                                    Button("Fotoğrafı kaldır", role: .destructive) { imageData = nil; photoItem = nil }
                                }
                            }
                            .buttonStyle(.borderless)
                        }
                    } header: { Text("Görsel") } footer: {
                        Text("Fotoğraf eklemezsen harekete ve kas grubuna göre bir figür gösterilir. Fotoğraf yalnızca bu cihazda (ve yedekte) saklanır.")
                    }
                    .onChange(of: photoItem) { _, item in
                        guard let item else { return }
                        Task {
                            if let raw = try? await item.loadTransferable(type: Data.self),
                               let prepared = ExerciseImageProcessing.prepare(raw) {
                                imageData = prepared
                            }
                        }
                    }
                    Section {
                        LabeledContent("Hareket", value: ex.name)
                        LabeledContent("Ekipman", value: ex.equipment.displayName)
                        LabeledContent("Kimlik", value: ex.exerciseId).font(.caption)
                    }
                    Section {
                        TextField("Ör. Koltuk 4, sırt pedi 2", text: $seat, axis: .vertical)
                            .lineLimit(1...3)
                    } header: { Text("Makine / koltuk ayarı") } footer: {
                        Text("Antrenman ekranında hareket başlığının altında gösterilir ve antrenman kaydına kopyalanır.")
                    }
                    if ex.equipment == .dumbbell || ex.equipment == .kettlebell {
                        Section {
                            Picker("Ağırlık girişi", selection: $loadMode) {
                                ForEach(LoadMode.allCases) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.segmented)
                        } footer: {
                            Text(loadMode == .perDumbbell ? "Tek dambılın ağırlığını gir. Hacim hesabında iki dambıl sayılır (×2)." : "İki dambılın toplam ağırlığını gir.")
                        }
                    }
                    Section {
                        Toggle("Harekete özel artış adımı", isOn: $useCustomIncrement)
                        if useCustomIncrement {
                            HStack {
                                TextField(Fmt.num(AppSettings.increment(for: ex.equipment)), text: $incrementText)
                                    .keyboardType(.decimalPad)
                                Text(unit.symbol).foregroundStyle(.secondary)
                            }
                        } else {
                            LabeledContent("Varsayılan", value: Fmt.weight(AppSettings.increment(for: ex.equipment)))
                        }
                    } header: { Text("Artış adımı") }
                    Section {
                        TextField("Ör. 5 7,5 10 12,5 15", text: $weightsText, axis: .vertical)
                            .keyboardType(.numbersAndPunctuation)
                            .lineLimit(2...6)
                        let parsed = WeightOptions.parseList(weightsText)
                        if !parsed.isEmpty {
                            Text("\(parsed.count) ağırlık: " + Array(Set(parsed)).sorted().map(WeightFormat.string).joined(separator: " · ") + " \(unit.symbol)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        DisclosureGroup("Aralıktan oluştur") {
                            HStack {
                                TextField("En az", text: $rangeFrom).keyboardType(.decimalPad)
                                TextField("En çok", text: $rangeTo).keyboardType(.decimalPad)
                                TextField("Adım", text: $rangeStep).keyboardType(.decimalPad)
                            }
                            Button("Listeye ekle") { addRange() }
                                .disabled(WeightFormat.parse(rangeFrom) == nil || WeightFormat.parse(rangeTo) == nil || WeightFormat.parse(rangeStep) == nil)
                        }
                    } header: { Text("Kullanılabilir ağırlıklar (\(unit.symbol))") } footer: {
                        Text("Salonundaki dambıl/makine kademeleri. Doluysa öneriler ve +/- tuşları yalnızca bu ağırlıkları kullanır; boşsa artış adımı kullanılır.")
                    }
                    Section("Ekipman notu") {
                        TextField("Ör. Sağdaki makine, kablo yüksekliği 7", text: $equipmentNotes, axis: .vertical).lineLimit(1...4)
                    }
                    Section("Form notu") {
                        TextField("Ör. Dirsekler 45°, kontrollü iniş", text: $formNotes, axis: .vertical).lineLimit(1...6)
                    }
                } else {
                    Section {
                        Text("Bu hareket katalogda yok (\(fallbackName.isEmpty ? exerciseId : fallbackName)).")
                        Button("Kataloğa ekle") {
                            let ex = Exercise(exerciseId: exerciseId, name: fallbackName.isEmpty ? ProgramExporter.humanize(exerciseId) : fallbackName,
                                              equipment: Equipment.infer(fromExerciseId: exerciseId))
                            context.insert(ex)
                            Persistence.save(context, "Hareket")
                            load()
                        }
                    }
                }
            }
            .navigationTitle("Ekipman ayarları")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Kaydet") { save() }.disabled(exercise == nil) }
            }
            .onAppear { if !loaded { load() } }
        }
    }

    private func load() {
        loaded = true
        guard let ex = HistoryService.exercise(exerciseId, context) else { exercise = nil; return }
        exercise = ex
        useCustomIncrement = ex.incrementOverride != nil
        incrementText = ex.incrementOverride.map(Fmt.num) ?? ""
        weightsText = ex.availableWeights.map(Fmt.num).joined(separator: " ")
        seat = ex.seatSettings
        loadMode = ex.loadMode
        equipmentNotes = ex.notes
        formNotes = ex.formNotes
        imageData = ex.imageData
    }

    private func addRange() {
        guard let a = WeightFormat.parse(rangeFrom), let b = WeightFormat.parse(rangeTo), let st = WeightFormat.parse(rangeStep) else { return }
        let values = WeightOptions.range(from: a, to: b, step: st)
        let existing = WeightOptions.parseList(weightsText)
        weightsText = Array(Set(existing + values)).sorted().map(WeightFormat.string).joined(separator: " ")
    }

    private func save() {
        guard let ex = exercise else { return }
        ex.incrementOverride = useCustomIncrement ? UnitFormat.parseToKg(incrementText, unit: unit).flatMap { $0 > 0 ? $0 : nil } : nil
        ex.availableWeights = Array(Set(WeightOptions.parseList(weightsText))).sorted().map { unit.toKg($0) }
        ex.seatSettings = seat.trimmingCharacters(in: .whitespacesAndNewlines)
        ex.loadMode = loadMode
        ex.notes = equipmentNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        ex.formNotes = formNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        if ex.imageData != imageData { ex.imageData = imageData }
        if Persistence.save(context, "Ekipman ayarı") {
            onSaved?(ex)
            dismiss()
        }
    }
}

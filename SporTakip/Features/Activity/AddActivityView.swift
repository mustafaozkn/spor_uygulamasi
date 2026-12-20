import SwiftData
import SwiftUI

/// Manuel spor/aktivite ekleme ve düzenleme (geçmiş, bugün veya planlanan)
struct AddActivityView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [UserProfile]

    let day: Date
    let editing: ManualActivity?

    @State private var kind: ActivityKind
    @State private var minutes: Int
    @State private var intensity: Intensity
    @State private var hasStartTime: Bool
    @State private var startTime: Date
    @State private var deviceWorn: Bool
    @State private var isPlanned: Bool
    @State private var overrideKcal: Bool
    @State private var kcalText: String
    @State private var note: String
    @State private var confirmDelete = false

    init(day: Date, kind: ActivityKind?, editing: ManualActivity?) {
        self.day = day
        self.editing = editing
        let k = editing?.kind ?? kind ?? .volleyball
        _kind = State(initialValue: k)
        _minutes = State(initialValue: editing?.minutes ?? k.quickDurations[1])
        _intensity = State(initialValue: editing?.intensity ?? .moderate)
        _hasStartTime = State(initialValue: editing?.startTime != nil)
        _startTime = State(initialValue: editing?.startTime ?? Self.defaultStart(day))
        _deviceWorn = State(initialValue: editing?.deviceWorn ?? false)
        _isPlanned = State(initialValue: editing?.isPlanned ?? (ActivityDay.phase(of: day) == .future))
        _overrideKcal = State(initialValue: editing?.kcalOverride != nil)
        _kcalText = State(initialValue: editing?.kcalOverride.map { String(Int($0)) } ?? "")
        _note = State(initialValue: editing?.isFromWorkout == true ? "" : (editing?.note ?? ""))
    }

    static func defaultStart(_ day: Date) -> Date {
        if ActivityDay.isSameDay(day, .now) { return .now.addingTimeInterval(-3600) }
        return ActivityDay.calendar.date(bySettingHour: 19, minute: 0, second: 0, of: day) ?? day
    }

    private var isWorkout: Bool { editing?.isFromWorkout == true }
    private var weightKg: Double { EnergyCalculationService(context: context).weightKg(on: day) }

    /// Ekranda gösterilen tahmin (net kcal)
    private var estimate: Double {
        if isWorkout, let e = editing?.estimatedKcal { return e }
        return EnergyMath.netKcal(met: kind.met(intensity), weightKg: weightKg, minutes: Double(minutes))
    }

    private var isFavorite: Bool { profiles.first?.favoriteKinds.contains(kind) ?? false }

    var body: some View {
        NavigationStack {
            Form {
                typeSection
                timeSection
                energySection
                Section("Not") {
                    TextField(isWorkout ? "Not (antrenman adı korunur)" : "İsteğe bağlı not", text: $note, axis: .vertical)
                }
                if editing != nil {
                    Section {
                        Button("Aktiviteyi sil", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(editing == nil ? "Aktivite ekle" : "Aktiviteyi düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Kaydet") { save() }.disabled(minutes <= 0) }
            }
            .confirmationDialog("Aktivite silinsin mi?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Sil", role: .destructive) {
                    if let e = editing { ActivityService(context: context).delete(e) }
                    dismiss()
                }
            } message: {
                Text(isWorkout ? "Antrenman kaydı silinmez; yalnızca bu enerji kaydı kaldırılır." : "Bu işlem geri alınamaz.")
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var typeSection: some View {
        Section {
            if isWorkout {
                LabeledContent("Tür", value: kind.title)
            } else {
                Picker("Tür", selection: $kind) {
                    ForEach(ActivityKind.allCases.filter { $0 != .strength }) { k in
                        Label(k.title, systemImage: k.systemImage).tag(k)
                    }
                }
                .onChange(of: kind) { _, k in if editing == nil { minutes = k.quickDurations[1] } }
                Button {
                    ActivityService(context: context).toggleFavorite(kind)
                } label: {
                    Label(isFavorite ? "Favorilerden çıkar" : "Favorilere ekle", systemImage: isFavorite ? "star.fill" : "star")
                }
            }
            Picker("Yoğunluk", selection: $intensity) {
                ForEach(Intensity.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            if !isWorkout {
                Toggle("Planlanan (henüz yapılmadı)", isOn: $isPlanned)
            }
        } footer: {
            Text(isPlanned ? "Planlanan aktivite, gün bitmeden önce kalori hedefinin öngörüsüne eklenir. Aynı türde bir aktivite gerçekleşirse plan tekrar sayılmaz." : "Tarih: \(Fmt.day(day))")
        }
    }

    private var timeSection: some View {
        Section {
            Stepper("Süre: \(minutes) dk", value: $minutes, in: 5...600, step: 5)
            HStack {
                ForEach(kind.quickDurations, id: \.self) { m in
                    Button("\(m)") { minutes = m }
                        .buttonStyle(.bordered)
                        .tint(minutes == m ? .accentColor : .gray)
                }
            }
            Toggle("Başlangıç saati", isOn: $hasStartTime)
            if hasStartTime {
                DatePicker("Saat", selection: $startTime, displayedComponents: .hourAndMinute)
            }
            Toggle("Telefon/saat üzerimdeydi", isOn: $deviceWorn)
        } header: {
            Text("Süre")
        } footer: {
            Text("Saat girersen Apple Health'te aynı zamana denk gelen antrenman otomatik eşleşir ve tekrar sayılmaz. \"Üzerimdeydi\" seçiliyse bu aktivitenin enerjisi/adımları Apple Health verisinde zaten bulunduğu için ikinci kez eklenmez.")
        }
    }

    private var energySection: some View {
        Section {
            LabeledContent("Tahmini enerji", value: "~\(Fmt.kcalExact(estimate))")
            Toggle("Elle düzelt", isOn: $overrideKcal)
            if overrideKcal {
                TextField("kcal", text: $kcalText).keyboardType(.numberPad)
            }
        } header: {
            Text("Enerji (tahmini)")
        } footer: {
            if isWorkout, let n = editing?.estimateNote, !n.isEmpty {
                Text(n)
            } else {
                Text("Net MET tahmini: (MET − 1) × \(EnergyCalculator.fmt(weightKg)) kg × süre. BMR zaten günlük harcamada olduğu için yalnızca ek enerji sayılır. Değer yaklaşıktır.")
            }
        }
    }

    private func save() {
        let override = overrideKcal ? Double(kcalText.replacingOccurrences(of: ",", with: ".")) : nil
        let start: Date? = hasStartTime ? combine(day, startTime) : nil
        let service = ActivityService(context: context)
        if let a = editing {
            if !isWorkout { a.kind = kind; a.note = note; a.isPlanned = isPlanned }
            else if !note.isEmpty { a.note = note }
            a.minutes = minutes
            a.intensity = intensity
            a.startTime = start
            if start == nil && !isWorkout { a.date = ActivityService.anchor(day) }
            a.deviceWorn = deviceWorn
            a.kcalOverride = override
            service.save(a)
        } else {
            service.addActivity(kind: kind, on: day, minutes: minutes, intensity: intensity, startTime: start,
                                kcalOverride: override, deviceWorn: deviceWorn, isPlanned: isPlanned, note: note)
        }
        dismiss()
    }

    private func combine(_ day: Date, _ time: Date) -> Date {
        let c = ActivityDay.calendar.dateComponents([.hour, .minute], from: time)
        return ActivityDay.calendar.date(bySettingHour: c.hour ?? 12, minute: c.minute ?? 0, second: 0, of: day) ?? day
    }
}

/// Manuel adım: özel miktar, yürüme süresinden tahmin veya düzenleme
struct StepEntrySheet: View {
    enum Mode { case custom, duration }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let day: Date
    let editing: ManualStepEntry?
    @State private var mode: Mode
    @State private var stepsText: String
    @State private var minutes = 20
    @State private var intensity: Intensity = .moderate
    @State private var note: String
    @State private var category: ManualStepCategory
    @State private var hasTime: Bool
    @State private var startTime: Date
    @State private var timedMinutes: Int

    init(day: Date, mode: Mode, editing: ManualStepEntry?) {
        self.day = day
        self.editing = editing
        _mode = State(initialValue: mode)
        _stepsText = State(initialValue: editing.map { String($0.steps) } ?? "")
        _note = State(initialValue: editing?.note ?? "")
        _category = State(initialValue: editing?.category ?? .movement)
        _hasTime = State(initialValue: editing?.startTime != nil)
        _startTime = State(initialValue: editing?.startTime ?? .now)
        _timedMinutes = State(initialValue: editing?.minutes ?? 20)
    }

    /// Saat girildiğinde aralığın süresi: süreden eklemede yürüme süresi, aksi halde kullanıcının girdiği süre
    private var windowMinutes: Int { mode == .duration && editing == nil ? minutes : timedMinutes }

    private var steps: Int {
        mode == .duration && editing == nil
            ? EnergyMath.stepsFromWalking(minutes: minutes, intensity: intensity)
            : Int(stepsText.filter(\.isNumber)) ?? 0
    }

    var body: some View {
        NavigationStack {
            Form {
                if editing == nil {
                    Picker("Yöntem", selection: $mode) {
                        Text("Özel miktar").tag(Mode.custom)
                        Text("Yürüme süresinden").tag(Mode.duration)
                    }
                    .pickerStyle(.segmented)
                }
                if mode == .duration && editing == nil {
                    Section {
                        Stepper("Süre: \(minutes) dk", value: $minutes, in: 5...300, step: 5)
                        Picker("Tempo", selection: $intensity) {
                            Text("Yavaş").tag(Intensity.light)
                            Text("Normal").tag(Intensity.moderate)
                            Text("Hızlı").tag(Intensity.high)
                        }
                        .pickerStyle(.segmented)
                        LabeledContent("Tahmini adım", value: Fmt.int(steps))
                    } footer: {
                        Text("Dakikada \(EnergyMath.walkingCadence(intensity)) adım varsayılır.")
                    }
                } else {
                    Section {
                        TextField("Adım", text: $stepsText).keyboardType(.numberPad)
                    }
                }
                Section {
                    Picker("Sınıf", selection: $category) {
                        ForEach(ManualStepCategory.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Bu adımlar ne?")
                } footer: {
                    Text(category.explanation)
                }
                Section {
                    Toggle("Saatini biliyorum", isOn: $hasTime)
                    if hasTime {
                        DatePicker("Başlangıç", selection: $startTime, displayedComponents: .hourAndMinute)
                        if !(mode == .duration && editing == nil) {
                            Stepper("Süre: \(timedMinutes) dk", value: $timedMinutes, in: 5...300, step: 5)
                        }
                    }
                } footer: {
                    Text("Saat girersen Apple Health antrenmanları ve aynı saatteki aktivitelerle karşılaştırılır; çakışan kısım iki kez sayılmaz.")
                }
                Section {
                    TextField("Not (ör. telefonsuz yürüyüş)", text: $note)
                } footer: {
                    Text("Yalnızca telefonun/saatin kaydetmediği hareketi gir. Değer tahmini olarak etiketlenir ve Apple Health'e yazılmaz.")
                }
                if let e = editing {
                    Section {
                        Button("Kaydı sil", role: .destructive) {
                            ActivityService(context: context).deleteSteps(e)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? "Manuel adım ekle" : "Manuel adımı düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") { save() }.disabled(steps <= 0 || steps > 100_000)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let service = ActivityService(context: context)
        let time: Date? = hasTime ? startTime : nil
        if let e = editing {
            // Süreden girilen kaydın süresi korunur; saatsiz özel kayıtta süre temizlenir
            let newMinutes: Int?? = hasTime ? .some(timedMinutes) : (e.source == .duration ? Optional<Int?>.none : .some(nil))
            let newTime: Date?? = .some(time)
            service.updateSteps(e, steps: steps, note: note, category: category, startTime: newTime, minutes: newMinutes)
        } else if mode == .duration {
            service.addSteps(steps, on: day, source: .duration, minutes: minutes, note: note, category: category, startTime: time)
        } else {
            service.addSteps(steps, on: day, source: .custom, minutes: hasTime ? windowMinutes : nil, note: note,
                             category: category, startTime: time)
        }
        dismiss()
    }
}

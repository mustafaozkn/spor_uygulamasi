import SwiftData
import SwiftUI

struct ProgramsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Program.updatedAt, order: .reverse) private var programs: [Program]
    @State private var showImport = false
    @State private var showRoutineBuilder = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                let gym = programs.filter { !$0.isArchived && !$0.isHomeRoutine }
                let home = programs.filter { !$0.isArchived && $0.isHomeRoutine }
                let archived = programs.filter(\.isArchived)
                if programs.isEmpty {
                    EmptyStateView(systemImage: "list.bullet.rectangle", title: "Program yok",
                                   message: "Sağ üstteki + ile ChatGPT'den aldığın JSON programı içe aktar.")
                        .listRowBackground(Color.clear)
                }
                if !gym.isEmpty {
                    Section("Spor salonu programları") {
                        ForEach(gym) { p in NavigationLink(value: p) { row(p) } }
                    }
                }
                Section {
                    ForEach(home) { p in NavigationLink(value: p) { row(p) } }
                    Button { showRoutineBuilder = true } label: { Label("Ev rutini oluştur", systemImage: "plus") }
                } header: {
                    Text("Ev rutinleri")
                } footer: {
                    Text("Core, esneme ve hareketlilik rutinleri. Ana programın A-B-C sırasını etkilemez.")
                }
                if !archived.isEmpty {
                    Section("Arşiv") {
                        ForEach(archived) { p in NavigationLink(value: p) { row(p) } }
                    }
                }
                Section {
                    NavigationLink { ExerciseCatalogView() } label: { Label("Hareket kataloğu", systemImage: "dumbbell") }
                    NavigationLink { SchemaHelpView() } label: { Label("JSON şeması ve ChatGPT promptu", systemImage: "curlybraces") }
                }
            }
            .navigationTitle("Programlar")
            .navigationDestination(for: Program.self) { ProgramDetailView(program: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { showImport = true } label: { Label("JSON içe aktar", systemImage: "square.and.arrow.down") }
                        Button { showRoutineBuilder = true } label: { Label("Ev rutini oluştur", systemImage: "house") }
                        Button {
                            do { try SampleProgram.install(context: context) } catch { errorMessage = error.localizedDescription }
                        } label: { Label("Örnek programı yükle", systemImage: "sparkles") }
                    } label: {
                        Image(systemName: "plus.circle.fill").font(.title2)
                    }
                    .accessibilityLabel("Program ekle")
                }
            }
            .sheet(isPresented: $showImport) { ImportProgramView(target: nil) }
            .sheet(isPresented: $showRoutineBuilder) { RoutineBuilderView() }
            .alert("Hata", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("Tamam", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
        }
    }

    private func row(_ p: Program) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(p.name).font(.headline)
                if p.isActive && !p.isArchived && !p.isHomeRoutine { Pill(text: "Aktif") }
                if p.isHomeRoutine { Pill(text: RoutineType(rawValue: p.routineType)?.title ?? "Ev", color: .secondary) }
            }
            Text("v\(p.currentVersion?.declaredVersion ?? 0) · \(p.days.map(\.dayId).joined(separator: "-")) · \(p.versions.count) versiyon")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct ProgramDetailView: View {
    @Bindable var program: Program
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showUpdate = false
    @State private var exportText: String?
    @State private var showDelete = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(program.name).font(.title2.weight(.bold))
                    if !program.summary.isEmpty { Text(program.summary).foregroundStyle(.secondary) }
                    HStack(spacing: 6) {
                        Pill(text: "v\(program.currentVersion?.declaredVersion ?? 0)")
                        Pill(text: program.programId, color: .secondary)
                        if let t = program.daysPerWeekText { Pill(text: t, color: .secondary) }
                    }
                }
            }

            if program.isHomeRoutine {
                Section {
                    Label("Ev rutini – ana programın rotasyonunu etkilemez.", systemImage: "house")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if program.days.count > 1 {
            Section {
                Picker("Sıradaki antrenman", selection: Binding(
                    get: { program.nextDay?.dayId ?? "" },
                    set: { program.lastCompletedDayId = Rotation.lastCompletedValue(makingNext: $0, dayIds: program.days.map(\.dayId)) })) {
                    ForEach(program.days) { d in Text("\(d.dayId) · \(d.name)").tag(d.dayId) }
                }
            } header: {
                Text("Rotasyon")
            } footer: {
                Text("Sıralı rotasyon: haftadan bağımsız ilerler. Bir hafta yalnızca A ve B yapıldıysa sıradaki C olur.")
            }
            }

            if let version = program.currentVersion {
                ForEach(version.sortedDays) { day in
                    Section("\(day.dayId) · \(day.name)") {
                        ForEach(day.sortedExercises) { te in
                            HStack(spacing: 12) {
                                ExerciseThumbnail(exerciseId: te.exerciseId, name: te.name, muscleGroup: te.muscleGroup, size: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(te.name).font(.subheadline.weight(.semibold))
                                    Text(templateLine(te)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }

            Section("İşlemler") {
                if !program.isHomeRoutine && (!program.isActive || program.isArchived) {
                    Button { ProgramImporter(context: context).setActive(program) } label: {
                        Label("Aktif program yap", systemImage: "star")
                    }
                }
                Button { showUpdate = true } label: { Label("JSON ile güncelle", systemImage: "arrow.triangle.2.circlepath") }
                Button {
                    if let v = program.currentVersion { exportText = ProgramExporter.json(for: v, context: context) }
                } label: { Label("JSON olarak dışa aktar", systemImage: "square.and.arrow.up") }
                NavigationLink { VersionHistoryView(program: program) } label: {
                    Label("Versiyon geçmişi (\(program.versions.count))", systemImage: "clock.arrow.circlepath")
                }
                Button {
                    program.isArchived.toggle()
                    if program.isArchived { program.isActive = false }
                    Persistence.save(context)
                } label: {
                    Label(program.isArchived ? "Arşivden çıkar" : "Arşivle", systemImage: "archivebox")
                }
                Button(role: .destructive) { showDelete = true } label: { Label("Programı sil", systemImage: "trash") }
            }
        }
        .navigationTitle(program.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showUpdate) { ImportProgramView(target: program) }
        .sheet(isPresented: Binding(get: { exportText != nil }, set: { if !$0 { exportText = nil } })) {
            ExportSheet(title: "Program JSON", text: exportText ?? "",
                        fileName: "\(program.programId)_v\(program.currentVersion?.declaredVersion ?? 1).json")
        }
        .alert("Program silinsin mi?", isPresented: $showDelete) {
            Button("Sil", role: .destructive) {
                // Önce ekrandan çık, sonra sil (silinmiş nesneye erişimi önler)
                let toDelete = program
                let ctx = context
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    ctx.delete(toDelete)
                    Persistence.save(ctx)
                }
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Program ve bütün versiyonları silinir. Geçmiş antrenman kayıtların ve hareket geçmişin SİLİNMEZ.")
        }
    }

    private func templateLine(_ te: TemplateExercise) -> String {
        var parts = [te.targetText]
        if te.warmupSets > 0 { parts.append("+\(te.warmupSets) ısınma") }
        parts.append("\(te.restSeconds) sn")
        if let r = te.targetRIR { parts.append("RIR \(WeightFormat.string(r))") }
        if let w = te.targetWeight { parts.append("Hedef \(Fmt.weight(w))") }
        if !te.muscleGroup.isEmpty { parts.append(MuscleNames.display(te.muscleGroup)) }
        return parts.joined(separator: " · ")
    }
}

struct VersionHistoryView: View {
    var program: Program
    @Environment(\.modelContext) private var context
    @State private var exportItem: (text: String, name: String)?
    @State private var showExport = false

    var body: some View {
        List {
            ForEach(program.sortedVersions) { v in
                Section {
                    LabeledContent("Import tarihi", value: "\(Fmt.day(v.importedAt)) \(Fmt.time(v.importedAt))")
                    LabeledContent("Günler", value: v.sortedDays.map(\.dayId).joined(separator: ", "))
                    LabeledContent("Hareket sayısı", value: "\(v.days.reduce(0) { $0 + $1.exercises.count })")
                    DisclosureGroup("İçerik") {
                        ForEach(v.sortedDays) { d in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(d.dayId) · \(d.name)").font(.subheadline.weight(.semibold))
                                Text(d.sortedExercises.map { "\($0.name) \($0.targetText)" }.joined(separator: "\n"))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Button("Orijinal JSON'u görüntüle / dışa aktar") {
                        exportItem = (v.sourceJSON, "\(program.programId)_v\(v.declaredVersion)_orijinal.json")
                        showExport = true
                    }
                } header: {
                    HStack {
                        Text("Versiyon \(v.declaredVersion)")
                        if v.isCurrent { Pill(text: "Güncel") } else { Pill(text: "Arşiv", color: .secondary) }
                    }
                }
            }
        }
        .navigationTitle("Versiyon geçmişi")
        .sheet(isPresented: $showExport) {
            ExportSheet(title: "Versiyon JSON", text: exportItem?.text ?? "", fileName: exportItem?.name ?? "program.json")
        }
    }
}

struct ExerciseCatalogView: View {
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var profileTarget: String?

    var body: some View {
        List {
            ForEach(exercises.filter { search.isEmpty || ExerciseSearch.matches(query: search, name: $0.name, exerciseId: $0.exerciseId, muscleGroup: $0.muscleGroup) > 0 }) { ex in
                NavigationLink { ExerciseDetailView(exerciseId: ex.exerciseId) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ex.name)
                        Text("\(ex.exerciseId) · \(ex.equipment.displayName) · \(MuscleNames.display(ex.muscleGroup))")
                            .font(.caption).foregroundStyle(.secondary)
                        if !ex.equipmentSnapshot.isEmpty {
                            Text(ex.equipmentSnapshot).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                .swipeActions { Button("Ekipman") { profileTarget = ex.exerciseId }.tint(.accentColor) }
            }
        }
        .searchable(text: $search, prompt: "Hareket ara")
        .navigationTitle("Hareket kataloğu")
        .sheet(isPresented: Binding(get: { profileTarget != nil }, set: { if !$0 { profileTarget = nil } })) {
            if let id = profileTarget { ExerciseProfileView(exerciseId: id) }
        }
    }
}

struct SchemaHelpView: View {
    @State private var export: (String, String)?

    var body: some View {
        List {
            Section {
                Text("Programlar ChatGPT'den standart bir JSON olarak alınır. Her hareketin kalıcı bir exercise_id'si vardır; geçmiş bu kimlikle eşleştirilir. Programı güncellerken program_id aynı kalmalı, program_version artmalıdır.")
                    .font(.subheadline)
            }
            Section("ChatGPT") {
                Button { export = (PromptTemplates.programRequest, "chatgpt_program_prompt.txt") } label: {
                    Label("Yeni program isteme promptu", systemImage: "text.bubble")
                }
                if let url = Bundle.main.url(forResource: "sample_program", withExtension: "json"),
                   let text = try? String(contentsOf: url, encoding: .utf8) {
                    Button { export = (text, "sample_program.json") } label: {
                        Label("Örnek program JSON", systemImage: "curlybraces")
                    }
                }
            }
            Section("Alanlar") {
                field("schema_version", "Zorunlu. \"1.1\" (\"1.0\" dosyaları da kabul edilir).")
                field("category / routine_type", "1.1, isteğe bağlı. \"gym\" (varsayılan) veya \"home\" (ev rutini). routine_type: core, stretching, mobility.")
                field("program_id", "Zorunlu. Kalıcı program kimliği (küçük harf, rakam, _).")
                field("program_version", "Zorunlu. Her güncellemede artar.")
                field("name / description", "Program adı (zorunlu) ve açıklaması.")
                field("days_per_week", "{ \"min\": 2, \"max\": 3 }")
                field("rotation", "\"sequential\" (sıralı rotasyon).")
                field("weight_unit", "\"kg\" veya \"lb\".")
                field("exercise_library", "İsteğe bağlı. Alternatif hareketlerin tam tanımı.")
                field("workouts[].id / name", "Gün kimliği (A, B, C...) ve adı.")
                field("exercises[].exercise_id", "Zorunlu. Kalıcı hareket kimliği. Ekipman varyasyonları farklı kimlik almalı.")
                field("exercises[].entry_id", "İsteğe bağlı. Programdaki kaydın kimliği (yoksa üretilir).")
                field("sets / warmup_sets", "Çalışma seti (zorunlu) ve ısınma seti sayısı.")
                field("reps_min / reps_max", "Hedef tekrar aralığı (zorunlu). \"reps\": 10 veya \"8-12\" da kabul edilir.")
                field("rest_seconds", "Dinlenme süresi (yoksa 90 sn).")
                field("target_rir", "Hedef RIR (isteğe bağlı).")
                field("muscle_group / secondary_muscles", "Kas grubu istatistikleri için.")
                field("equipment", "barbell, dumbbell, machine, cable, smith_machine, kettlebell, bodyweight, band, other")
                field("alternatives", "Alternatif hareketlerin exercise_id listesi.")
                field("tracking", "1.1, isteğe bağlı. \"reps\" (varsayılan) veya \"time\" (süre bazlı: plank vb.).")
                field("duration_seconds_min / _max", "1.1. Süre bazlı hareketlerde hedef süre (sn). Tek değer için duration_seconds.")
                field("per_side", "1.1. true ise sol ve sağ tekrarları ayrı girilir (tek taraflı hareketler).")
                field("target_weight", "1.1. Hedef/başlangıç ağırlığı (weight_unit biriminde). Yalnızca geçmiş yoksa ön doldurma için kullanılır.")
            }
        }
        .navigationTitle("JSON şeması")
        .sheet(isPresented: Binding(get: { export != nil }, set: { if !$0 { export = nil } })) {
            ExportSheet(title: "Paylaş", text: export?.0 ?? "", fileName: export?.1 ?? "dosya.txt")
        }
    }

    private func field(_ name: String, _ desc: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.subheadline.monospaced().weight(.semibold))
            Text(desc).font(.caption).foregroundStyle(.secondary)
        }
    }
}

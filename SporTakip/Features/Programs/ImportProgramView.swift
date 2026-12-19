import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// JSON program import: yapıştır / dosya seç → doğrula → ön izleme → kaydet.
struct ImportProgramView: View {
    /// Belirli bir programı güncellemek için açıldıysa hedef program
    var target: Program?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Program.updatedAt, order: .reverse) private var programs: [Program]

    @State private var text = ""
    @State private var result: ValidationResult?
    @State private var showFilePicker = false
    @State private var fileError: String?
    @State private var saveError: String?

    var body: some View {
        NavigationStack {
            Group {
                if let result, let draft = result.draft {
                    ImportPreviewView(draft: draft, warnings: result.warnings, sourceJSON: text, target: target,
                                      programs: programs, saveError: $saveError) {
                        dismiss()
                    } onBack: {
                        self.result = nil
                    }
                } else {
                    inputForm
                }
            }
            .navigationTitle(target == nil ? "Program içe aktar" : "Programı güncelle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } } }
            .fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.json, .plainText, .text]) { res in
                switch res {
                case .success(let url):
                    do {
                        let data = try FileReader.read(url)
                        text = String(decoding: data, as: UTF8.self)
                        validate()
                    } catch {
                        fileError = "Dosya okunamadı: \(error.localizedDescription)"
                    }
                case .failure(let e):
                    fileError = e.localizedDescription
                }
            }
            .alert("Dosya hatası", isPresented: Binding(get: { fileError != nil }, set: { if !$0 { fileError = nil } })) {
                Button("Tamam", role: .cancel) {}
            } message: { Text(fileError ?? "") }
        }
    }

    private var trimmedIsEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var inputForm: some View {
        Form {
            if let target {
                Section {
                    Label("\(target.name) güncellenecek. Eski versiyon arşivlenir, geçmiş antrenmanlar korunur.", systemImage: "info.circle")
                        .font(.footnote)
                }
            }
            Section {
                HStack(spacing: 10) {
                    Button {
                        if let s = UIPasteboard.general.string { text = s; validate() }
                    } label: { Label("Panodan yapıştır", systemImage: "doc.on.clipboard") }
                        .buttonStyle(.secondary)
                    Button { showFilePicker = true } label: { Label("Dosya seç", systemImage: "folder") }
                        .buttonStyle(.secondary)
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }
            // Hatalar metnin ÜSTÜNDE gösterilir; uzun JSON'da aşağı kaydırmak gerekmez.
            if let result, !result.errors.isEmpty {
                Section {
                    ForEach(result.errors) { issue in
                        VStack(alignment: .leading, spacing: 2) {
                            if !issue.path.isEmpty {
                                Text(issue.path).font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                            Text(issue.message).font(.subheadline)
                        }
                    }
                } header: {
                    Label("\(result.errors.count) hata bulundu", systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                } footer: {
                    Text("Hiçbir veri değiştirilmedi. Metni düzeltip tekrar doğrulayın ya da ChatGPT'den düzeltilmiş JSON isteyin.")
                }
            }
            Section {
                // Sabit yükseklik: uzun metin kutunun içinde kayar, sayfanın kaydırılmasını engellemez.
                TextEditor(text: $text)
                    .font(.system(.caption2, design: .monospaced))
                    .frame(height: 200)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            } header: {
                Text("JSON metni")
            } footer: {
                if !trimmedIsEmpty {
                    HStack {
                        Text("\(text.count) karakter")
                        Spacer()
                        Button("Temizle", role: .destructive) { text = ""; result = nil }
                            .font(.footnote)
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Doğrula") { hideKeyboard(); validate() }
                    .fontWeight(.semibold)
                    .disabled(trimmedIsEmpty)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Klavyeyi kapat") { hideKeyboard() }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button { hideKeyboard(); validate() } label: {
                Label("Doğrula ve ön izle", systemImage: "checkmark.seal")
            }
            .buttonStyle(.primary)
            .disabled(trimmedIsEmpty)
            .opacity(trimmedIsEmpty ? 0.5 : 1)
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func validate() {
        result = ProgramSchema.validate(text: text)
        if result?.isValid == true { text = ProgramSchema.extractJSONText(text) }
    }
}

struct ImportPreviewView: View {
    var draft: ProgramDraft
    var warnings: [ValidationIssue]
    var sourceJSON: String
    var target: Program?
    var programs: [Program]
    @Binding var saveError: String?
    var onSaved: () -> Void
    var onBack: () -> Void

    @Environment(\.modelContext) private var context
    @State private var mode: ImportMode = .createNew
    @State private var activate = true
    @State private var links: [ExerciseLinkInfo] = []
    @State private var showWarnings = false

    private var sameIdProgram: Program? { programs.first { $0.programId == draft.programId } }
    private var updatable: [Program] { programs }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(draft.name).font(.title2.weight(.bold))
                    if !draft.description.isEmpty { Text(draft.description).font(.subheadline).foregroundStyle(.secondary) }
                    HStack(spacing: 6) {
                        Pill(text: draft.programId, color: .secondary)
                        Pill(text: "v\(draft.programVersion)")
                        Pill(text: "\(draft.workouts.count) gün · \(draft.totalExerciseCount) hareket", color: .secondary)
                        if draft.category == ProgramCategory.home.rawValue { Pill(text: "Ev rutini", color: .blue) }
                    }
                }
            }

            Section("Kaydetme şekli") {
                Picker("Kaydet", selection: $mode) {
                    Text("Yeni program olarak").tag(ImportMode.createNew)
                    ForEach(updatable) { p in
                        Text("Güncelle: \(p.name)").tag(ImportMode.update(programUID: p.uid))
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                modeExplanation
                if draft.category == ProgramCategory.home.rawValue {
                    Label("Ev rutini olarak kaydedilir; ana programın aktifliği ve A-B-C sırası değişmez.", systemImage: "house")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Toggle("Aktif program yap", isOn: $activate)
                }
            }

            if case .update(let uid) = mode, let p = programs.first(where: { $0.uid == uid }) {
                diffSection(p)
            }

            if !warnings.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showWarnings) {
                        ForEach(warnings) { w in
                            VStack(alignment: .leading, spacing: 2) {
                                if !w.path.isEmpty { Text(w.path).font(.caption.monospaced()).foregroundStyle(.secondary) }
                                Text(w.message).font(.footnote)
                            }
                        }
                    } label: {
                        Label("\(warnings.count) uyarı", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
            }

            ForEach(draft.workouts) { w in
                Section {
                    ForEach(Array(w.exercises.enumerated()), id: \.element.id) { idx, e in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(idx + 1)").font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(width: 18)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(e.name).font(.subheadline.weight(.semibold))
                                Text(detailLine(e)).font(.caption).foregroundStyle(.secondary)
                                if !e.alternatives.isEmpty {
                                    Text("Alternatif: \(e.alternatives.joined(separator: ", "))").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text("\(w.id) · \(w.name)")
                }
            }

            Section {
                ForEach(links) { link in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(link.definition.name).font(.subheadline)
                            Spacer()
                            status(link.status)
                        }
                        Text(link.definition.exerciseId).font(.caption.monospaced()).foregroundStyle(.secondary)
                        if case let .nameCollision(existingId, existingName) = link.status {
                            Text("Aynı isimde mevcut hareket: \(existingName) (\(existingId)). Kimlikler farklı olduğu için geçmişleri ayrı tutulacak.")
                                .font(.caption2).foregroundStyle(.orange)
                        }
                    }
                }
            } header: {
                Text("Hareket eşleştirme (exercise_id)")
            } footer: {
                Text("Eşleştirme yalnızca exercise_id ile yapılır. Aynı exercise_id daha önce kullanıldıysa bu hareket geçmiş kayıtlarla ilişkilendirilir.")
            }

            Section {
                Button("Geri dön ve JSON'u düzenle", action: onBack)
                    .frame(maxWidth: .infinity)
            }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Kaydet", action: save).fontWeight(.semibold)
            }
        }
        // Kaydet butonu her zaman ekranın altında görünür
        .safeAreaInset(edge: .bottom) {
            Button(action: save) { Label("Kaydet", systemImage: "checkmark") }
                .buttonStyle(.primary)
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(.bar)
        }
        .onAppear {
            links = ProgramImporter(context: context).linkInfo(for: draft)
            if let target { mode = .update(programUID: target.uid) }
            else if let same = sameIdProgram { mode = .update(programUID: same.uid) }
        }
        .alert("Kaydedilemedi", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(saveError ?? "") }
    }

    @ViewBuilder
    private var modeExplanation: some View {
        switch mode {
        case .createNew:
            if sameIdProgram != nil {
                Label("\"\(draft.programId)\" kimlikli bir program zaten var. Yeni program farklı bir kimlikle kaydedilecek.", systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        case .update(let uid):
            if let p = programs.first(where: { $0.uid == uid }) {
                updateExplanation(p)
            }
        }
    }

    private func updateExplanation(_ p: Program) -> some View {
        let current = p.currentVersion?.declaredVersion ?? 0
        return VStack(alignment: .leading, spacing: 4) {
            Label("Mevcut v\(current) arşivlenecek, v\(draft.programVersion) aktif olacak. Geçmiş antrenmanlar silinmez.", systemImage: "archivebox")
                .font(.caption).foregroundStyle(.secondary)
            if draft.programVersion <= current {
                Label("program_version (\(draft.programVersion)) mevcut versiyondan (\(current)) büyük değil. Yine de yeni versiyon olarak kaydedilecek.", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
            if p.programId != draft.programId {
                Label("program_id farklı (\(p.programId) ≠ \(draft.programId)). Mevcut kimlik korunacak.", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
    }

    /// Güncellemede eski ve yeni versiyon arasındaki farklar
    @ViewBuilder
    private func diffSection(_ p: Program) -> some View {
        if let v = p.currentVersion, let old = ProgramExporter.draft(for: v, context: context) {
            let diff = ProgramDiff.compute(old: old, new: draft, unit: AppSettings.unit)
            Section {
                if diff.isEmpty {
                    Label("Program içeriğinde değişiklik yok.", systemImage: "equal.circle").font(.footnote)
                } else {
                    ForEach(diff.programLines) { diffLine($0) }
                    ForEach(diff.days) { day in
                        if day.status != nil || !day.lines.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(day.title).font(.subheadline.weight(.semibold))
                                    if let st = day.status { Pill(text: kindTitle(st), color: kindColor(st)) }
                                }
                                ForEach(day.lines) { diffLine($0) }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            } header: {
                Text("Değişiklikler (v\(v.declaredVersion) → v\(draft.programVersion))")
            } footer: {
                Text("Geçmiş antrenmanlar değişmez; kaldırılan hareketlerin geçmişi exercise_id altında korunur.")
            }
        }
    }

    private func diffLine(_ l: ProgramDiff.Line) -> some View {
        Label {
            Text(l.text).font(.caption)
        } icon: {
            Image(systemName: kindIcon(l.kind)).foregroundStyle(kindColor(l.kind))
        }
    }

    private func kindIcon(_ k: ProgramDiff.Kind) -> String {
        switch k {
        case .added: return "plus.circle.fill"
        case .removed: return "minus.circle.fill"
        case .changed: return "pencil.circle.fill"
        case .moved: return "arrow.up.arrow.down.circle.fill"
        }
    }

    private func kindColor(_ k: ProgramDiff.Kind) -> Color {
        switch k {
        case .added: return .green
        case .removed: return .red
        case .changed: return .orange
        case .moved: return .blue
        }
    }

    private func kindTitle(_ k: ProgramDiff.Kind) -> String {
        switch k {
        case .added: return "Yeni gün"
        case .removed: return "Kaldırıldı"
        case .changed: return "Değişti"
        case .moved: return "Taşındı"
        }
    }

    private func status(_ s: ExerciseLinkInfo.Status) -> some View {
        switch s {
        case .new: return Pill(text: "Yeni", color: .blue)
        case .linked(_, let sessions): return Pill(text: sessions > 0 ? "Geçmiş: \(sessions)" : "Mevcut", color: .green)
        case .nameCollision: return Pill(text: "Yeni (isim benzer)", color: .orange)
        }
    }

    private func detailLine(_ e: DraftExercise) -> String {
        var parts = [e.targetText]
        if e.warmupSets > 0 { parts.append("+\(e.warmupSets) ısınma") }
        parts.append("\(e.restSeconds) sn")
        if let r = e.targetRIR { parts.append("RIR \(WeightFormat.string(r))") }
        if let w = e.targetWeight { parts.append("Hedef \(Fmt.weight(w))") }
        if !e.muscleGroup.isEmpty { parts.append(MuscleNames.display(e.muscleGroup)) }
        parts.append(e.equipment.displayName)
        return parts.joined(separator: " · ")
    }

    private func save() {
        do {
            try ProgramImporter(context: context).apply(draft: draft, sourceJSON: sourceJSON, mode: mode, activate: activate)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onSaved()
        } catch {
            saveError = error.localizedDescription
        }
    }
}

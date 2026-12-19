import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    /// Sayfa olarak açıldığında "Bitti" düğmesi
    var showsDone = false
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.exportActivity) private var exportActivity = false
    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.system.rawValue
    @AppStorage(SettingsKey.restNotifications) private var restNotifications = true
    @AppStorage(SettingsKey.keepScreenAwake) private var keepScreenAwake = true
    @AppStorage(SettingsKey.autoStartRest) private var autoStartRest = true
    @AppStorage(SettingsKey.warmupRestSeconds) private var warmupRest = 60
    @AppStorage(SettingsKey.showRIR) private var showRIR = true
    @AppStorage(SettingsKey.weightUnit) private var unitRaw = WeightUnit.kg.rawValue
    @AppStorage(SettingsKey.trackSetStart) private var trackSetStart = false
    @AppStorage(SettingsKey.liveActivities) private var liveActivities = true

    @State private var backupDocument: JSONFileDocument?
    @State private var showBackupExporter = false
    @State private var showRestorePicker = false
    @State private var pendingRestore: BackupFile?
    @State private var message: (title: String, text: String)?
    @State private var performanceDays = 30
    @State private var exportSheet: (title: String, text: String, file: String)?

    var body: some View {
        NavigationStack {
            Form {
                Section("Görünüm") {
                    Picker("Tema", selection: $themeRaw) {
                        ForEach(AppTheme.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    Toggle("RIR sütununu göster", isOn: $showRIR)
                }

                Section {
                    Picker("Ağırlık birimi", selection: $unitRaw) {
                        ForEach(WeightUnit.allCases) { Text($0.symbol).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Birim")
                } footer: {
                    Text("Kayıtlar her zaman kg olarak saklanır; birim değiştirmek geçmiş veriyi değiştirmez, yalnızca gösterimi ve girişi çevirir.")
                }

                Section {
                    Toggle("Set bitince sayacı başlat", isOn: $autoStartRest)
                    Toggle("Dinlenme bitince bildirim", isOn: $restNotifications)
                    Toggle("Kilit ekranında dinlenme sayacı", isOn: $liveActivities)
                    Toggle("Antrenmanda ekranı açık tut", isOn: $keepScreenAwake)
                    Stepper("Isınma seti dinlenmesi: \(warmupRest) sn", value: $warmupRest, in: 15...180, step: 15)
                    Toggle("Set başlangıcını kaydet", isOn: $trackSetStart)
                } header: {
                    Text("Antrenman")
                } footer: {
                    Text("Set başlangıcı açıksa set numarasına dokunarak seti başlatırsın; böylece gerçek set süresi, dinlenme ve hareket geçiş süresi ayrı ayrı ölçülür. Kapalıyken bu süreler ölçülmüş gibi gösterilmez.")
                }

                Section {
                    ForEach([Equipment.barbell, .dumbbell, .machine, .cable, .smithMachine, .kettlebell], id: \.self) { eq in
                        IncrementRow(equipment: eq, unit: WeightUnit(rawValue: unitRaw) ?? .kg)
                            .id("\(eq.rawValue)-\(unitRaw)")
                    }
                } header: {
                    Text("Ağırlık artış adımı")
                } footer: {
                    Text("Bütün setlerde üst tekrar sınırına ulaştığında önerilecek artış miktarı (seçili birimde). Hareket bazında farklı adım veya kullanılabilir ağırlık listesi, antrenmanda hareket menüsü → Ekipman ayarları'ndan girilir. Öneri otomatik uygulanmaz.")
                }

                Section {
                    Stepper("Son \(performanceDays) gün", value: $performanceDays, in: 7...180, step: 7)
                    Toggle("Aktivite ve enerji verilerini ekle", isOn: $exportActivity)
                    Button {
                        let json = PerformanceExporter.export(days: performanceDays, context: context, includeActivity: exportActivity)
                        let intro = PromptTemplates.performanceIntro + (exportActivity ? PromptTemplates.activityNote : "")
                        exportSheet = ("Performans verisi", intro + json, "performans_\(performanceDays)gun.txt")
                    } label: { Label("Performans verilerimi dışa aktar", systemImage: "square.and.arrow.up") }
                    Button {
                        exportSheet = ("ChatGPT promptu", PromptTemplates.programRequest, "chatgpt_program_prompt.txt")
                    } label: { Label("Yeni program isteme promptu", systemImage: "text.bubble") }
                } header: {
                    Text("ChatGPT")
                } footer: {
                    Text("Performans dışa aktarımı; aktif programı, antrenman kayıtlarını, hareket özetlerini ve vücut ölçülerini içerir. \"Aktivite ve enerji\" açıksa profil, günlük adımlar (Apple Health ve manuel ayrı), aktiviteler, tahmini enerji ve kalori hedefi de eklenir. Uygulama hiçbir veriyi göndermez; metni sen kopyalayıp paylaşırsın.")
                }

                Section {
                    Button {
                        do {
                            backupDocument = JSONFileDocument(data: try BackupService(context: context).makeBackup())
                            showBackupExporter = true
                        } catch {
                            message = ("Yedek alınamadı", error.localizedDescription)
                        }
                    } label: { Label("Yedek al (Dosyalar'a kaydet)", systemImage: "externaldrive.badge.plus") }
                    Button { showRestorePicker = true } label: { Label("Yedekten geri yükle", systemImage: "arrow.counterclockwise") }
                } header: {
                    Text("Veri")
                } footer: {
                    Text("Bütün veriler yalnızca bu cihazda saklanır ve internet olmadan çalışır. Yedeği iCloud Drive'a kaydedersen cihaz değişiminde geri yükleyebilirsin.")
                }

                Section("Hakkında") {
                    LabeledContent("Sürüm", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                    LabeledContent("JSON şema sürümü", value: ProgramSchema.currentVersion)
                    NavigationLink("JSON şeması") { SchemaHelpView() }
                }
            }
            .navigationTitle("Ayarlar")
            .toolbar {
                if showsDone {
                    ToolbarItem(placement: .confirmationAction) { Button("Bitti") { dismiss() } }
                }
            }
            .fileExporter(isPresented: $showBackupExporter, document: backupDocument, contentType: .json,
                          defaultFilename: BackupService.fileName()) { result in
                switch result {
                case .success: message = ("Yedek kaydedildi", "Yedek dosyası başarıyla kaydedildi.")
                case .failure(let e): message = ("Yedek kaydedilemedi", e.localizedDescription)
                }
            }
            .fileImporter(isPresented: $showRestorePicker, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    do {
                        pendingRestore = try BackupFile.decode(try FileReader.read(url))
                    } catch {
                        message = ("Yedek okunamadı", "\(error.localizedDescription)\nMevcut verilerin değiştirilmedi.")
                    }
                case .failure(let e):
                    message = ("Dosya açılamadı", e.localizedDescription)
                }
            }
            .alert("Yedek geri yüklensin mi?", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } })) {
                Button("Geri yükle", role: .destructive) { restore() }
                Button("Vazgeç", role: .cancel) { pendingRestore = nil }
            } message: {
                if let f = pendingRestore {
                    Text("\(Fmt.day(f.exportedAt)) tarihli yedek: \(f.programs.count) program, \(f.sessions.count) antrenman, \(f.measurements.count) ölçüm.\n\nMevcut bütün veriler bu yedekle DEĞİŞTİRİLECEK. Güvenlik için mevcut verinin otomatik bir kopyası alınır.")
                }
            }
            .alert(message?.title ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Tamam", role: .cancel) {}
            } message: { Text(message?.text ?? "") }
            .sheet(isPresented: Binding(get: { exportSheet != nil }, set: { if !$0 { exportSheet = nil } })) {
                ExportSheet(title: exportSheet?.title ?? "", text: exportSheet?.text ?? "", fileName: exportSheet?.file ?? "export.txt")
            }
        }
    }

    private func restore() {
        guard let file = pendingRestore else { return }
        pendingRestore = nil
        do {
            let s = try BackupService(context: context).restore(file)
            message = ("Geri yükleme tamamlandı", "\(s.programs) program, \(s.sessions) antrenman, \(s.exercises) hareket, \(s.measurements) ölçüm, \(s.activities) aktivite, \(s.manualSteps) manuel adım kaydı yüklendi.")
        } catch {
            message = ("Geri yükleme başarısız", "\(error.localizedDescription)\nÖnceki verilerin geri getirildi.")
        }
    }
}

private struct IncrementRow: View {
    var equipment: Equipment
    var unit: WeightUnit
    @AppStorage private var value: Double

    init(equipment: Equipment, unit: WeightUnit) {
        self.equipment = equipment
        self.unit = unit
        _value = AppStorage(wrappedValue: unit.defaultIncrement(for: equipment), SettingsKey.increment(equipment, unit: unit))
    }

    var body: some View {
        Stepper(value: $value, in: 0.25...20, step: unit == .kg ? 0.25 : 0.5) {
            HStack {
                Text(equipment.displayName)
                Spacer()
                Text("\(WeightFormat.string(value)) \(unit.symbol)").monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }
}

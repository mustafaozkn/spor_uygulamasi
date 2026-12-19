import SwiftData
import SwiftUI

/// Kullanıcı profili ve Apple Health bağlantısı
struct ProfileView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var health = HealthKitService.shared
    @State private var data = ProfileData.initial
    @State private var waistText = ""
    @State private var healthEnabled = false
    @State private var loaded = false
    @State private var confirmClear = false

    private var bmr: Double { EnergyMath.bmr(weightKg: data.weightKg, heightCm: data.heightCm, age: data.age, sex: data.sex) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("Yaş: \(data.age)", value: $data.age, in: 14...90)
                    Picker("Cinsiyet", selection: $data.sex) {
                        ForEach(Sex.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Stepper("Boy: \(Int(data.heightCm)) cm", value: $data.heightCm, in: 130...220, step: 1)
                    Stepper("Kilo: \(EnergyCalculator.fmt(data.weightKg)) kg", value: $data.weightKg, in: 35...250, step: 0.5)
                    HStack {
                        Text("Bel çevresi (cm)")
                        Spacer()
                        TextField("—", text: $waistText).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
                    }
                } header: {
                    Text("Vücut")
                } footer: {
                    Text("Enerji hesabında o güne kadarki son tartım (Ölçümler), yoksa Apple Health kilosu, o da yoksa buradaki kilo kullanılır. BMR (Mifflin-St Jeor): \(Fmt.kcalExact(bmr)).")
                }

                Section {
                    Picker("Meslek", selection: $data.occupation) {
                        ForEach(Occupation.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Günlük hareket (spor hariç)", selection: $data.activityLevel) {
                        ForEach(ActivityLevel.allCases) { Text($0.title).tag($0) }
                    }
                    HStack {
                        Text("Haftalık spor günü")
                        Spacer()
                        TextField("2-3", text: $data.trainingDaysText).multilineTextAlignment(.trailing).frame(width: 80)
                    }
                } header: {
                    Text("Aktivite")
                } footer: {
                    Text("Günlük hareket seviyesi yalnızca adım/Health verisi olmayan günlerde kullanılır ve sporu içermez; sporlar ayrıca eklenir, böylece aynı enerji iki kez sayılmaz.")
                }

                Section {
                    Picker("Hedef", selection: $data.goal) {
                        ForEach(FitnessGoal.allCases) { Text($0.title).tag($0) }
                    }
                } header: {
                    Text("Hedef")
                } footer: {
                    Text(goalFooter)
                }

                healthSection
            }
            .navigationTitle("Profil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Kaydet") { save(); dismiss() } }
            }
            .onAppear(perform: load)
            .confirmationDialog("Apple Health önbelleği silinsin mi?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Önbelleği sil", role: .destructive) { HealthKitService.clearCache(context: context) }
            } message: {
                Text("Yalnızca uygulamanın kopyası silinir; Apple Health'teki verilerine dokunulmaz.")
            }
        }
    }

    private var goalFooter: String {
        switch data.goal {
        case .fatLoss: return "Ölçülü açık: harcamanın %20'si, en fazla 500 kcal."
        case .recomp: return "Hafif açık: harcamanın %10'u, en fazla 300 kcal. Protein ve kuvvet antrenmanıyla kas korunurken yağ azaltılır."
        case .maintain: return "Açık yok: harcama kadar."
        case .gain: return "Hafif fazla: harcamanın %10'u, en fazla 300 kcal."
        }
    }

    private var healthSection: some View {
        Section {
            if health.isAvailable {
                Toggle("Apple Health verilerini kullan", isOn: $healthEnabled)
                    .onChange(of: healthEnabled) { _, on in
                        guard loaded else { return }
                        let p = ActivityService.profile(context)
                        p.healthKitEnabled = on
                        Persistence.save(context, "Profil")
                        if on {
                            Task {
                                _ = await health.requestAuthorization()
                                await health.sync(context: context, days: 30)
                            }
                        }
                    }
                if healthEnabled {
                    Button {
                        Task { await health.sync(context: context, days: 30) }
                    } label: {
                        HStack {
                            Label("Şimdi yenile (son 30 gün)", systemImage: "arrow.clockwise")
                            if health.isSyncing { Spacer(); ProgressView() }
                        }
                    }
                    if let s = health.lastSync { LabeledContent("Son okuma", value: Fmt.time(s)) }
                }
                Button("Apple Health önbelleğini sil", role: .destructive) { confirmClear = true }
            } else {
                Text("Bu cihazda Apple Health kullanılamıyor.")
            }
        } header: {
            Text("Apple Health")
        } footer: {
            Text("Yalnızca okuma izni istenir: adım, yürüme/koşu mesafesi, aktif ve dinlenme enerjisi, antrenmanlar, kilo ve uyku. Apple Health'e hiçbir şey yazılmaz. Veriler yalnızca bu cihazda tutulur ve hiçbir servise gönderilmez. İzni Ayarlar > Sağlık > Veri Erişimi'nden değiştirebilirsin; izin yoksa uygulama manuel kayıtlarla çalışır.")
        }
    }

    private func load() {
        guard !loaded else { return }
        let p = ActivityService.profile(context)
        data = p.data
        waistText = p.waistCm.map { EnergyCalculator.fmt($0) } ?? ""
        healthEnabled = p.healthKitEnabled
        DispatchQueue.main.async { loaded = true }
    }

    private func save() {
        let p = ActivityService.profile(context)
        var d = data
        d.waistCm = Double(waistText.replacingOccurrences(of: ",", with: "."))
        p.apply(d)
        p.healthKitEnabled = healthEnabled
        Persistence.save(context, "Profil")
    }
}

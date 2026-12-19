import SwiftData
import SwiftUI

extension Fmt {
    static let trLocale = Locale(identifier: "tr_TR")
    static func int(_ v: Int) -> String { v.formatted(.number.locale(trLocale)) }
    static func kcal(_ v: Double) -> String { "\(int(EnergyMath.round10(v))) kcal" }
    static func kcalExact(_ v: Double) -> String { "\(int(Int(v.rounded()))) kcal" }
    static func steps(_ v: Double?) -> String { v.map { int(Int($0.rounded())) } ?? "veri yok" }

    static func dayTitle(_ d: Date, now: Date = .now) -> String {
        let cal = ActivityDay.calendar
        if cal.isDateInToday(d) { return "Bugün" }
        if cal.isDateInYesterday(d) { return "Dün" }
        if cal.isDateInTomorrow(d) { return "Yarın" }
        return day(d)
    }
}

/// Günlük Aktivite ve Enerji ekranı: bugün ne kadar yemeli?
struct ActivityDayView: View {
    @Environment(\.modelContext) private var context
    @State private var health = HealthKitService.shared
    @State private var day = ActivityDay.start(.now)
    @State private var sheet: ActivitySheet?
    @State private var showSettings = false
    @State private var didBackfill = false

    // Değişiklikleri izlemek için (ekran yeniden hesaplanır)
    @Query private var profiles: [UserProfile]
    @Query private var stepEntries: [ManualStepEntry]
    @Query private var activityRecords: [ManualActivity]
    @Query private var healthDays: [DailyActivity]
    @Query private var measurements: [BodyMeasurement]
    @Query private var sessions: [WorkoutSession]

    var body: some View {
        NavigationStack {
            ScrollView {
                content(service: EnergyCalculationService(context: context))
                    .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Aktivite")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { sheet = .profile } label: { Image(systemName: "person.crop.circle") }
                        .accessibilityLabel("Profil")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Ayarlar")
                }
            }
            .refreshable { await health.sync(context: context, days: 15, endingAt: min(day, .now)) }
            .sheet(item: $sheet) { s in sheetView(s) }
            .sheet(isPresented: $showSettings) { SettingsView(showsDone: true) }
            .task(id: day) {
                if !didBackfill {
                    didBackfill = true
                    ActivityService(context: context).backfillWorkouts()
                }
                await health.syncIfNeeded(day: day, context: context)
            }
        }
    }

    @ViewBuilder
    private func content(service: EnergyCalculationService) -> some View {
        let energy = service.day(day)
        let weekly = service.weekly(endingAt: day)
        VStack(spacing: 16) {
            DayNavigator(day: $day)
            if !(profiles.first?.healthKitEnabled ?? false) {
                HealthBanner(available: health.isAvailable) { sheet = .profile }
            } else if let e = health.lastError {
                Text(e).font(.caption).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
            }
            EnergyHeroCard(energy: energy, goal: profiles.first?.goal ?? .recomp)
            StepsCard(energy: energy, healthEnabled: profiles.first?.healthKitEnabled ?? false,
                      onQuickAdd: { add(steps: $0) }, onSheet: { sheet = $0 })
            ActivitiesCard(energy: energy, favorites: profiles.first?.favoriteKinds ?? [],
                           onQuickAdd: { kind, minutes in addActivity(kind, minutes) },
                           onSheet: { sheet = $0 },
                           onMarkDone: { ActivityService(context: context).markDone($0) })
            EnergyBreakdownCard(energy: energy)
            WeeklyEnergyCard(weekly: weekly, trend: service.trend(), adjustment: profiles.first?.calorieAdjustment ?? 0,
                             onApply: { service.applyAdjustment($0) }, onReset: { service.resetAdjustment() })
            NavigationLink {
                WeeklyReportView()
            } label: {
                Label("Haftalık enerji raporu", systemImage: "doc.text.magnifyingglass")
            }
            .buttonStyle(.secondary)
            NavigationLink {
                ActivityStatsView()
            } label: {
                Label("Aktivite ve enerji istatistikleri", systemImage: "chart.bar.xaxis")
            }
            .buttonStyle(.secondary)
        }
    }

    @ViewBuilder
    private func sheetView(_ s: ActivitySheet) -> some View {
        switch s {
        case .profile: ProfileView()
        case .addActivity(let kind): AddActivityView(day: day, kind: kind, editing: nil)
        case .editActivity(let a): AddActivityView(day: day, kind: a.kind, editing: a)
        case .customSteps: StepEntrySheet(day: day, mode: .custom, editing: nil)
        case .durationSteps: StepEntrySheet(day: day, mode: .duration, editing: nil)
        case .editSteps(let e): StepEntrySheet(day: day, mode: .custom, editing: e)
        }
    }

    private func add(steps: Int) {
        ActivityService(context: context).addSteps(steps, on: day, source: .quick)
    }

    private func addActivity(_ kind: ActivityKind, _ minutes: Int) {
        let planned = ActivityDay.phase(of: day) == .future
        ActivityService(context: context).addActivity(kind: kind, on: day, minutes: minutes, intensity: .moderate, isPlanned: planned)
    }
}

enum ActivitySheet: Identifiable {
    case profile
    case addActivity(ActivityKind?)
    case editActivity(ManualActivity)
    case customSteps
    case durationSteps
    case editSteps(ManualStepEntry)

    var id: String {
        switch self {
        case .profile: return "profile"
        case .addActivity(let k): return "add-\(k?.rawValue ?? "")"
        case .editActivity(let a): return "edit-\(a.uid)"
        case .customSteps: return "custom"
        case .durationSteps: return "duration"
        case .editSteps(let e): return "steps-\(e.uid)"
        }
    }
}

// MARK: - Gün seçici

private struct DayNavigator: View {
    @Binding var day: Date
    private var maxDay: Date { ActivityDay.add(7, to: .now) }

    var body: some View {
        HStack {
            Button { day = ActivityDay.add(-1, to: day) } label: {
                Image(systemName: "chevron.left").font(.headline).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Önceki gün")
            Spacer()
            VStack(spacing: 2) {
                Text(Fmt.dayTitle(day)).font(.headline)
                DatePicker("Gün", selection: Binding(get: { day }, set: { day = ActivityDay.start($0) }),
                           in: ...maxDay, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
            }
            Spacer()
            Button { day = ActivityDay.add(1, to: day) } label: {
                Image(systemName: "chevron.right").font(.headline).frame(width: 44, height: 44)
            }
            .disabled(day >= ActivityDay.start(maxDay))
            .accessibilityLabel("Sonraki gün")
        }
    }
}

private struct HealthBanner: View {
    var available: Bool
    var onConnect: () -> Void

    var body: some View {
        Card {
            Label("Apple Health bağlı değil", systemImage: "heart.text.square").font(.subheadline.weight(.semibold))
            Text(available
                 ? "Adım, aktif enerji ve antrenmanları okumak için profilden Apple Health'i bağlayabilirsin. Bağlamadan da manuel kayıtlarla çalışır; eksik veriler sıfır sayılmaz."
                 : "Bu cihazda Apple Health kullanılamıyor. Uygulama manuel kayıtlarla çalışır.")
                .font(.caption).foregroundStyle(.secondary)
            if available {
                Button("Profil ve Apple Health", action: onConnect).font(.subheadline)
            }
        }
    }
}

// MARK: - Üç ana değer

private struct EnergyHeroCard: View {
    let energy: EnergyDay
    let goal: FitnessGoal

    private var phaseText: String {
        switch energy.phase {
        case .complete: return "Gerçekleşen gün"
        case .inProgress: return "Gün sonu öngörüsü"
        case .future: return "Plana göre öngörü"
        }
    }

    private var deficitTitle: String { energy.target.totalDeficit >= 0 ? "Hedef açık" : "Hedef fazla" }

    var body: some View {
        Card {
            HStack {
                Text(ActivityDay.isSameDay(energy.date, .now) ? "Bugünkü kalori hedefi" : "Kalori hedefi · \(Fmt.dayTitle(energy.date))").font(.headline)
                Spacer()
                Pill(text: "tahmini", color: .orange)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Tüketilmesi önerilen").font(.caption).foregroundStyle(.secondary)
                Text("\(Fmt.int(energy.target.recommended)) kcal")
                    .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                    .minimumScaleFactor(0.6)
                    .accessibilityLabel("Tüketilmesi önerilen \(energy.target.recommended) kilokalori")
            }
            HStack(spacing: 10) {
                StatTile(title: "Tahmini harcama", value: Fmt.kcal(energy.result.tdee), systemImage: "flame")
                StatTile(title: deficitTitle, value: "\(Fmt.int(abs(energy.target.totalDeficit))) kcal",
                         systemImage: energy.target.totalDeficit >= 0 ? "arrow.down.circle" : "arrow.up.circle")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("\(phaseText) · Hedef: \(goal.title)")
                if energy.result.isProjection {
                    Text("Şimdiye kadar aktif enerji: \(Fmt.kcal(energy.result.activeSoFar)). Gün bitmediği için günlük hareket geçmiş ortalamayla, planlanan sporlar eklenerek öngörüldü.")
                }
                if energy.target.floorApplied {
                    Text("Güvenli alt sınır uygulandı (en az \(Fmt.kcal(energy.target.floor))).")
                }
                if energy.target.capApplied {
                    Text("Toplam açık, harcamanın %25'i ile sınırlandı.")
                }
                Text("Tüm enerji değerleri tahminidir; tartı ve bel eğilimine göre haftalık değerlendir.")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Adımlar

private struct StepsCard: View {
    let energy: EnergyDay
    let healthEnabled: Bool
    var onQuickAdd: (Int) -> Void
    var onSheet: (ActivitySheet) -> Void

    private var healthText: String {
        if !healthEnabled { return "bağlı değil" }
        return Fmt.steps(energy.input.hkSteps)
    }

    var body: some View {
        Card {
            Label("Adımlar", systemImage: "figure.walk").font(.headline)
            HStack(spacing: 10) {
                StatTile(title: "Apple Health", value: healthText)
                StatTile(title: "Manuel (tahmini)", value: Fmt.int(energy.manualStepTotal))
                StatTile(title: "Toplam (tahmini)", value: Fmt.steps(energy.result.totalSteps))
            }
            HStack(spacing: 8) {
                ForEach([500, 1000, 2000], id: \.self) { n in
                    Button("+\(Fmt.int(n))") { onQuickAdd(n) }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("\(n) adım ekle")
                }
                Menu {
                    Button { onSheet(.customSteps) } label: { Label("Özel miktar", systemImage: "number") }
                    Button { onSheet(.durationSteps) } label: { Label("Yürüme süresinden", systemImage: "timer") }
                } label: {
                    Label("Diğer", systemImage: "plus").lineLimit(1).fixedSize()
                }
                .buttonStyle(.bordered)
            }
            .font(.subheadline)
            if !energy.manualSteps.isEmpty {
                VStack(spacing: 0) {
                    ForEach(energy.manualSteps) { e in
                        StepEntryRow(entry: e) { onSheet(.editSteps(e)) }
                        if e.uid != energy.manualSteps.last?.uid { Divider() }
                    }
                }
            }
            Text(energy.countedManualStepsNote)
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private extension EnergyDay {
    var countedManualStepsNote: String {
        var t = "Manuel adımlar yalnızca telefonun kaydetmediği hareket içindir ve tahminidir; Apple Health'e yazılmaz."
        if manualStepTotal > 0, Int(result.countedManualSteps) < manualStepTotal {
            t += " Bu günün \(Fmt.int(manualStepTotal - Int(result.countedManualSteps))) manuel adımı telefonsuz yapılan sporun içinde sayıldı."
        }
        return t
    }
}

private struct StepEntryRow: View {
    let entry: ManualStepEntry
    var onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("+\(Fmt.int(entry.steps)) adım").font(.subheadline.weight(.medium))
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Pill(text: "tahmini", color: .orange)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    private var detail: String {
        var parts = [entry.source.title]
        if let m = entry.minutes { parts.append("\(m) dk") }
        if !entry.note.isEmpty { parts.append(entry.note) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Aktiviteler

private struct ActivitiesCard: View {
    let energy: EnergyDay
    let favorites: [ActivityKind]
    var onQuickAdd: (ActivityKind, Int) -> Void
    var onSheet: (ActivitySheet) -> Void
    var onMarkDone: (ManualActivity) -> Void

    private var healthWorkouts: [EnergyComponent] { energy.result.activities.filter { $0.id.hasPrefix("hk-") } }

    var body: some View {
        Card {
            HStack {
                Label("Aktiviteler", systemImage: "sportscourt").font(.headline)
                Spacer()
                Button { onSheet(.addActivity(nil)) } label: { Label("Ekle", systemImage: "plus.circle.fill") }
                    .font(.subheadline)
            }
            if !favorites.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(favorites) { kind in favoriteMenu(kind) }
                    }
                }
            }
            if energy.activities.isEmpty && healthWorkouts.isEmpty {
                Text("Bu gün için aktivite yok. Planladığın sporu da ekleyebilirsin; gün sonu öngörüsüne katılır.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(energy.activities) { a in
                ActivityRow(activity: a, component: energy.result.activities.first { $0.id == a.uid.uuidString },
                            onEdit: { onSheet(.editActivity(a)) }, onMarkDone: { onMarkDone(a) })
            }
            ForEach(healthWorkouts) { c in
                HealthWorkoutRow(component: c)
            }
        }
    }

    private func favoriteMenu(_ kind: ActivityKind) -> some View {
        Menu {
            Section(kind.title) {
                ForEach(kind.quickDurations, id: \.self) { m in
                    Button("\(m) dk") { onQuickAdd(kind, m) }
                }
                Button("Ayrıntılı ekle…") { onSheet(.addActivity(kind)) }
            }
        } label: {
            Label(kind.title, systemImage: kind.systemImage)
                .font(.subheadline)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Color.accentColor.opacity(0.12), in: Capsule())
        }
    }
}

struct EnergyStatusBadge: View {
    let component: EnergyComponent?

    var body: some View {
        if let c = component {
            switch c.status {
            case .excluded:
                Pill(text: c.detail?.contains("eşleşti") == true ? "Apple Health'le eşleşti – tekrar sayılmadı" : "sayılmadı", color: .gray)
            case .includedInHealth:
                Pill(text: "aktif enerjiye dahil", color: .teal)
            case .planned:
                Pill(text: "planlanan", color: .purple)
            case .counted:
                Pill(text: c.source.title, color: c.source == .measured ? .green : .orange)
            }
        }
    }
}

private struct ActivityRow: View {
    let activity: ManualActivity
    let component: EnergyComponent?
    var onEdit: () -> Void
    var onMarkDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: onEdit) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: activity.kind.systemImage).font(.title3).frame(width: 30)
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.subheadline.weight(.medium))
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("~\(Fmt.kcalExact(component?.kcal ?? 0))").font(.subheadline.monospacedDigit())
                        EnergyStatusBadge(component: component)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if activity.isPlanned && ActivityDay.phase(of: activity.date) != .future {
                Button("Yapıldı olarak işaretle", action: onMarkDone).font(.caption).buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 4)
    }

    private var title: String {
        activity.isFromWorkout ? "\(activity.kind.title) · \(activity.note)" : activity.kind.title
    }

    private var subtitle: String {
        var parts = ["\(activity.minutes) dk", activity.intensity.title]
        if let s = activity.startTime { parts.append(Fmt.time(s)) }
        if activity.deviceWorn { parts.append("cihaz üzerindeydi") }
        if activity.kcalOverride != nil { parts.append("kcal elle düzeltildi") }
        if activity.isFromWorkout { parts.append("SporTakip antrenmanı") }
        else if !activity.note.isEmpty { parts.append(activity.note) }
        return parts.joined(separator: " · ")
    }
}

private struct HealthWorkoutRow: View {
    let component: EnergyComponent

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: component.kind?.systemImage ?? "heart.fill").font(.title3).frame(width: 30).foregroundStyle(.pink)
            VStack(alignment: .leading, spacing: 2) {
                Text(component.label).font(.subheadline.weight(.medium))
                Text("Apple Health · \(component.minutes ?? 0) dk").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text("\(Fmt.kcalExact(component.kcal))").font(.subheadline.monospacedDigit())
                EnergyStatusBadge(component: component)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Hesap dökümü

private struct EnergyBreakdownCard: View {
    let energy: EnergyDay

    private var r: DayEnergyResult { energy.result }
    private var counted: [EnergyComponent] { r.activities.filter(\.isCounted) }

    var body: some View {
        Card {
            HStack {
                Label("Enerji harcaması", systemImage: "flame").font(.headline)
                Spacer()
                Text("tahmini").font(.caption).foregroundStyle(.orange)
            }
            Text("Yöntem: \(r.method.title)").font(.caption).foregroundStyle(.secondary)
            VStack(spacing: 6) {
                row(r.ree.label, r.ree.kcal, r.ree.source.title)
                row(energy.phase == .complete ? "Günlük hareket" : "Günlük hareket (öngörü)", r.projectedMovement, r.movement.source.title)
                ForEach(counted) { c in
                    row(c.status == .planned ? "\(c.label) (plan)" : c.label, c.kcal, c.source.title)
                }
                row("Besinlerin termik etkisi (TEF)", r.tef, "tahmini")
                Divider()
                HStack {
                    Text("Toplam (TDEE)").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(Fmt.kcal(r.tdee)).font(.subheadline.weight(.semibold).monospacedDigit())
                }
            }
            DisclosureGroup("Nasıl hesaplandı?") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("BMR (Mifflin-St Jeor): \(Fmt.kcalExact(r.bmr)) · kilo \(EnergyCalculator.fmt(energy.input.weightKg)) kg")
                    if let d = r.movement.detail { Text("Hareket: \(d)") }
                    ForEach(r.activities.filter { !$0.isCounted }) { c in
                        Text("\(c.label): \(c.detail ?? "sayılmadı")")
                    }
                    ForEach(r.notes, id: \.self) { Text("• \($0)") }
                    Text(targetExplanation)
                    Text("Aktiviteler net MET ile eklenir ((MET−1) × kg × saat); Apple Health'te kayıtlı enerji ikinci kez sayılmaz.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
            }
            .font(.subheadline)
        }
    }

    private var targetExplanation: String {
        let t = energy.target
        var s = "Kalori hedefi: TDEE \(Fmt.kcal(r.tdee))"
        s += " − hedef açığı \(Fmt.int(Int(t.goalDeficit.rounded())))"
        s += " − tahmin payı \(Fmt.int(Int(t.estimateBuffer.rounded())))"
        if t.adjustment != 0 { s += " + onaylı düzeltme \(Fmt.int(Int(t.adjustment)))" }
        s += ". Tahmini spor kalorilerinin bir kısmı (en fazla 200 kcal) hedefe eklenmez."
        return s
    }

    private func row(_ title: String, _ kcal: Double, _ source: String) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Text(source).font(.caption2).foregroundStyle(.secondary)
            Spacer()
            Text(Fmt.kcalExact(kcal)).font(.subheadline.monospacedDigit())
        }
    }
}

// MARK: - Haftalık ve eğilim

private struct WeeklyEnergyCard: View {
    let weekly: WeeklyEnergySummary
    let trend: TrendAssessment
    let adjustment: Double
    var onApply: (Int) -> Void
    var onReset: () -> Void
    @State private var confirm = false

    var body: some View {
        Card {
            Label("Son 7 gün", systemImage: "calendar").font(.headline)
            HStack(spacing: 10) {
                StatTile(title: "Ort. harcama", value: Fmt.kcal(weekly.averageTDEE))
                StatTile(title: "Ort. kalori hedefi", value: Fmt.kcal(weekly.averageTarget))
            }
            HStack(spacing: 10) {
                StatTile(title: "Ort. adım", value: Fmt.steps(weekly.averageSteps))
                StatTile(title: "Antrenman/spor günü", value: "\(weekly.trainingDays)/\(weekly.days)")
            }
            Divider()
            Label("2-4 haftalık değerlendirme", systemImage: "chart.line.uptrend.xyaxis").font(.subheadline.weight(.semibold))
            ForEach(trend.reasons, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
            if trend.suggestedDelta != 0 {
                Button {
                    confirm = true
                } label: {
                    Label("Öneriyi uygula: \(trend.suggestedDelta > 0 ? "+" : "")\(trend.suggestedDelta) kcal/gün", systemImage: "checkmark.circle")
                }
                .buttonStyle(.bordered)
                .disabled(!trend.canApply)
            }
            if adjustment != 0 {
                HStack {
                    Text("Onaylı düzeltme: \(adjustment > 0 ? "+" : "")\(Int(adjustment)) kcal/gün").font(.caption)
                    Spacer()
                    Button("Sıfırla", role: .destructive, action: onReset).font(.caption)
                }
            }
            Text("Kalori hedefi kendiliğinden değişmez; öneriyi sen onaylarsın.").font(.caption2).foregroundStyle(.secondary)
        }
        .confirmationDialog("Kalori hedefi değiştirilsin mi?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Uygula (\(trend.suggestedDelta > 0 ? "+" : "")\(trend.suggestedDelta) kcal)") { onApply(trend.suggestedDelta) }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Bu düzeltme bütün günlerin kalori hedefine eklenir. En az 14 gün sonra yeniden değerlendirilir.")
        }
    }
}

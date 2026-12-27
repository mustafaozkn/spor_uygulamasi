#if DEBUG
import Foundation
import SwiftData
import UIKit

/// Yalnızca DEBUG derlemesinde, başlatma argümanlarıyla çalışan kontroller (CI kullanır):
///  - `-SporTakipSmokeTest`: Entegrasyon testleri. Her senaryo kendi **bellek içi** veritabanında
///    çalışır; gerçek kullanıcı verisine dokunmaz. Sonuç: Documents/smoke_result.txt
///  - `-SporTakipMigrationCheck`: Eski sürümün oluşturduğu GERÇEK veritabanının yeni şemayla
///    açıldığını ve verinin korunduğunu doğrular. Sonuç: Documents/migration_result.txt
@MainActor
enum SmokeTest {
    static let argument = "-SporTakipSmokeTest"
    static let migrationArgument = "-SporTakipMigrationCheck"

    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains(argument) }
    static var isMigrationCheckRequested: Bool { ProcessInfo.processInfo.arguments.contains(migrationArgument) }

    /// Bir kontrol çalıştırıldıysa true (uygulama açılış işleri atlanır)
    @discardableResult
    static func runRequested(context: ModelContext) -> Bool {
        if isMigrationCheckRequested { MigrationCheck.run(context: context) }
        if isRequested { IntegrationTests.runAll() }
        return isMigrationCheckRequested || isRequested
    }

    static func write(_ text: String, to file: String) {
        let url = URL.documentsDirectory.appending(path: file)
        try? text.write(to: url, atomically: true, encoding: .utf8)
        print("\(file):", text)
    }
}

struct TestFailure: Error, CustomStringConvertible {
    var description: String
    init(_ d: String) { description = d }
}

/// Basit test yardımcısı
final class Checker {
    var failures: [String] = []
    let scenario: String
    init(_ scenario: String) { self.scenario = scenario }
    func check(_ c: Bool, _ m: @autoclosure () -> String) { if !c { failures.append("[\(scenario)] \(m())") } }
    func near(_ a: Double?, _ b: Double, _ m: String, tol: Double = 0.01) {
        guard let a else { failures.append("[\(scenario)] \(m): nil"); return }
        if abs(a - b) > tol { failures.append("[\(scenario)] \(m): \(a) ≠ \(b)") }
    }
}

// MARK: - Entegrasyon testleri (bellek içi)

@MainActor
enum IntegrationTests {
    typealias Scenario = (name: String, run: @MainActor (ModelContext, Checker) throws -> Void)

    static let scenarios: [Scenario] = [
        ("temel akış ve rotasyon", { try IntegrationTests.basicFlow($0, $1) }),
        ("tekrar değerleri otomatik doldurulmaz", { try IntegrationTests.noAutoFill($0, $1) }),
        ("alternatif seçiminde geçmiş korunur", { try IntegrationTests.replacementPreservesHistory($0, $1) }),
        ("kütüphaneden alternatif seçimi", { try IntegrationTests.catalogReplacement($0, $1) }),
        ("enerji: eksik Health günü, dinlenme ortalaması, adım sınıfı", { try IntegrationTests.energyDataQuality($0, $1) }),
        ("program güncellemesi geçmişi korur + fark", { try IntegrationTests.programUpdatePreservesHistory($0, $1) }),
        ("ev rutini ana rotasyonu etkilemez", { try IntegrationTests.homeRoutineIsolation($0, $1) }),
        ("kg/lb tutarlılığı", { try IntegrationTests.unitsConsistency($0, $1) }),
        ("ekipman profili ve öneri motoru", { try IntegrationTests.equipmentProfile($0, $1) }),
        ("süre ölçümü", { try IntegrationTests.timingBreakdown($0, $1) }),
        ("dinlenme sayacı kalıcılığı", { try IntegrationTests.restTimerPersistence($0, $1) }),
        ("yedek gidiş-dönüş (v1/v2 uyumu)", { try IntegrationTests.backupRoundtrip($0, $1) }),
        ("performans dışa aktarımı", { try IntegrationTests.performanceExport($0, $1) }),
        ("tek antrenman dışa aktarımı", { try IntegrationTests.sessionExport($0, $1) }),
        ("manuel adım: geçmiş gün ekle/düzenle/sil", { try IntegrationTests.manualStepsPastDay($0, $1) }),
        ("geçmiş tarihli ve planlanan aktivite", { try IntegrationTests.pastAndPlannedActivities($0, $1) }),
        ("antrenmandan aktivite kaydı", { try IntegrationTests.workoutActivityRecord($0, $1) }),
        ("eksik Apple Health verisi", { try IntegrationTests.missingHealthData($0, $1) }),
        ("Health antrenmanı mükerrer sayılmaz", { try IntegrationTests.healthDuplicate($0, $1) }),
        ("yedek v3: profil ve aktiviteler", { try IntegrationTests.activityBackup($0, $1) }),
        ("dışa aktarım: aktivite ve enerji", { try IntegrationTests.activityExport($0, $1) }),
        ("haftalık enerji raporu", { try IntegrationTests.weeklyEnergyReport($0, $1) }),
    ]

    static func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: Schema(AppSchema.models), configurations: config)
        let ctx = ModelContext(container)
        ctx.autosaveEnabled = false
        // Kapsayıcı bağlamla birlikte yaşamalı
        containers.append(container)
        return ctx
    }

    private static var containers: [ModelContainer] = []

    static func runAll() {
        let savedUnit = AppSettings.defaults.string(forKey: SettingsKey.weightUnit)
        AppSettings.defaults.set(WeightUnit.kg.rawValue, forKey: SettingsKey.weightUnit)
        defer { AppSettings.defaults.set(savedUnit ?? WeightUnit.kg.rawValue, forKey: SettingsKey.weightUnit) }

        var failures: [String] = []
        var passed = 0
        for s in scenarios {
            let c = Checker(s.name)
            do {
                let ctx = try makeContext()
                try s.run(ctx, c)
            } catch {
                c.failures.append("[\(s.name)] hata: \(error)")
            }
            if c.failures.isEmpty { passed += 1 } else { failures += c.failures }
            AppSettings.defaults.set(WeightUnit.kg.rawValue, forKey: SettingsKey.weightUnit)
        }
        containers.removeAll()
        let header = "\(passed)/\(scenarios.count) senaryo geçti"
        SmokeTest.write(failures.isEmpty ? "OK\n\(header)" : "FAIL\n\(header)\n" + failures.joined(separator: "\n"),
                        to: "smoke_result.txt")
    }

    // MARK: Yardımcılar

    static func sampleProgram(_ ctx: ModelContext) throws -> Program {
        try SampleProgram.install(context: ctx)
        guard let p = ProgramImporter(context: ctx).program(withProgramId: "full_body_abc") else { throw TestFailure("örnek program yok") }
        return p
    }

    /// Bir hareketin bütün çalışma setlerini verilen değerlerle tamamlar
    static func completeAll(_ se: SessionExercise, weight: Double?, reps: Int, service: WorkoutService, at: Date = .now) {
        for set in se.sortedSets where set.kind == .working {
            set.weight = weight
            set.reps = reps
            _ = service.complete(set, at: at)
        }
    }

    static func sampleJSON(_ edit: (inout [String: Any]) -> Void) throws -> String {
        guard let url = Bundle.main.url(forResource: "sample_program", withExtension: "json"),
              let text = try? String(contentsOf: url, encoding: .utf8),
              var obj = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { throw TestFailure("örnek okunamadı") }
        edit(&obj)
        return String(decoding: try JSONSerialization.data(withJSONObject: obj), as: UTF8.self)
    }

    static func importJSON(_ text: String, _ ctx: ModelContext, mode: ImportMode = .createNew, activate: Bool = true) throws -> Program {
        let r = ProgramSchema.validate(text: text)
        guard let d = r.draft, r.errors.isEmpty else { throw TestFailure("geçersiz JSON: \(r.errors)") }
        return try ProgramImporter(context: ctx).apply(draft: d, sourceJSON: text, mode: mode, activate: activate)
    }

    // MARK: 1) Temel akış (eski duman testinin yeni API ile karşılığı)

    static func basicFlow(_ ctx: ModelContext, _ c: Checker) throws {
        let program = try sampleProgram(ctx)
        c.check(program.isActive, "program aktif değil")
        c.check(program.days.map(\.dayId) == ["A", "B", "C"], "günler: \(program.days.map(\.dayId))")
        c.check(program.nextDay?.dayId == "A", "ilk gün A değil")
        let service = WorkoutService(context: ctx)
        let dayA = program.days[0]
        let s1 = service.start(day: dayA)
        c.check(s1.category == "gym", "kategori gym olmalı")
        let legPress = s1.sortedExercises[0]
        c.check(legPress.sets.count == 4, "leg press 1 ısınma + 3 set olmalı: \(legPress.sets.count)")
        for se in s1.sortedExercises { completeAll(se, weight: se === legPress ? 100 : 20, reps: se === legPress ? 12 : 9, service: service) }
        c.check(s1.completedWorkingSets.count == dayA.exercises.reduce(0) { $0 + $1.sets }, "tamamlanan set sayısı")
        service.finish(s1)
        c.check(s1.isFinished, "antrenman bitmedi")
        c.check(legPress.sets.count == 3, "boş ısınma seti silinmedi")
        c.check(program.nextDay?.dayId == "B", "rotasyon A→B")
        c.check(s1.planAdherence.skipped == 0, "atlanan set olmamalı")

        let s2 = service.start(day: program.nextDay!)
        if let first = s2.sortedExercises.first, let set = first.sortedSets.last {
            set.weight = 10; set.reps = 10; _ = service.complete(set)
        }
        service.finish(s2)
        c.check(program.nextDay?.dayId == "C", "rotasyon B→C")
        c.check(s2.planAdherence.skipped > 0, "B'de yapılmayan setler atlanan sayılmalı")

        let s3 = service.start(day: dayA)
        let lp3 = s3.sortedExercises[0]
        let working3 = lp3.sortedSets.filter { $0.kind == .working }
        c.check(working3.allSatisfy { $0.weight == 100 }, "son ağırlık doldurulmadı")
        c.check(working3.allSatisfy { $0.reps == nil }, "tekrarlar önceden doldurulmamalı")
        let advice = HistoryService.suggestion(for: lp3, ctx)
        c.check(advice.decision == .increase, "artış önerisi bekleniyordu: \(advice.headline)")
        c.near(advice.suggestedWeight, 102.5, "önerilen ağırlık")
        c.check(!advice.reasons.isEmpty, "gerekçe yok")
        c.check(working3.allSatisfy { $0.weight == 100 }, "öneri otomatik uygulandı")
        service.applyWeight(102.5, to: lp3)
        c.check(working3.allSatisfy { $0.weight == 102.5 }, "onaylı uygulama çalışmadı")
        c.check(HistoryService.activeSession(ctx)?.uid == s3.uid, "yarım antrenman bulunamadı")
        service.discard(s3)

        let bad = ProgramSchema.validate(text: "{\"schema_version\":\"1.0\",\"program_id\":\"x\"}")
        c.check(!bad.isValid && !bad.errors.isEmpty, "hatalı JSON kabul edildi")
    }

    // MARK: 2) Otomatik doldurma yok

    static func noAutoFill(_ ctx: ModelContext, _ c: Checker) throws {
        let program = try sampleProgram(ctx)
        let service = WorkoutService(context: ctx)
        let s = service.start(day: program.days[0])
        let chest = s.sortedExercises[1]
        let set = chest.sortedSets[0]
        set.weight = nil
        set.reps = nil
        c.check(service.complete(set) == .needsReps, "tekrarsız set tamamlanmamalı")
        c.check(!set.isCompleted && set.reps == nil, "tekrar uydurulmamalı")
        set.reps = 10
        c.check(service.complete(set) == .needsWeight, "makinede ağırlıksız set tamamlanmamalı")
        c.check(set.weight == nil, "ağırlık uydurulmamalı")
        set.weight = 40
        c.check(service.complete(set) == .completed, "geçerli set tamamlanmalı")

        // Taraf bazlı
        chest.perSide = true
        let s2 = chest.sortedSets[1]
        s2.weight = 40
        s2.repsLeft = 10
        c.check(service.complete(s2) == .needsBothSides, "tek taraf yetmemeli")
        s2.repsRight = 8
        c.check(service.complete(s2) == .completed && s2.reps == 8, "zayıf taraf esas alınmalı: \(String(describing: s2.reps))")
        chest.perSide = false

        // Süre bazlı
        let row = s.sortedExercises[2]
        row.tracking = .time
        row.equipmentRaw = Equipment.bodyweight.rawValue
        let t1 = row.sortedSets[0]
        t1.weight = nil
        c.check(service.complete(t1) == .needsDuration, "süresiz set tamamlanmamalı")
        let start = Date().addingTimeInterval(-40)
        service.startSet(t1, at: start)
        c.check(service.complete(t1, at: start.addingTimeInterval(40)) == .completed, "başlatılan süreli set")
        c.check(t1.durationSeconds == 40, "ölçülen süre 40 sn olmalı: \(String(describing: t1.durationSeconds))")

        // Bitirince dokunulmamış setler silinir, plan karşılaştırmasında atlanan olur
        service.finish(s)
        c.check(!s.sortedExercises[3].sets.contains { !$0.isCompleted && $0.reps == nil }, "dokunulmamış setler kaydedildi")
        c.check(s.planAdherence.skipped > 0, "atlanan setler sayılmadı")
        c.check(s.sortedExercises.count == program.days[0].exercises.count, "plandaki hareketler korunmalı (atlanan olarak)")
    }

    // MARK: 3) Hareket değişimi

    static func energyDataQuality(_ ctx: ModelContext, _ c: Checker) throws {
        let service = ActivityService(context: ctx)
        service.profile.healthKitEnabled = true
        let bmr = EnergyMath.bmr(weightKg: 80, heightCm: 177, age: 30, sex: .male)
        // 3 tam gün (gün bittikten sonra okunmuş) + 1 gün ortasında okunmuş (eksik) gün
        for i in 2...4 { healthDay(ctx, ActivityDay.add(-i, to: .now), steps: 8000, active: 400, resting: 1800) }
        let partialDay = ActivityDay.add(-1, to: .now)
        healthDay(ctx, partialDay, steps: 2500, active: 120, resting: 850)
        HealthKitService.row(for: ActivityDay.key(partialDay), date: partialDay, context: ctx).lastSyncedAt =
            ActivityDay.calendar.date(bySettingHour: 11, minute: 0, second: 0, of: partialDay)
        try ctx.save()
        let energy = EnergyCalculationService(context: ctx)
        let today = energy.day(.now)
        c.check(today.input.restingReferenceDays == 3, "dinlenme ortalaması yalnızca 3 tam gün: \(today.input.restingReferenceDays)")
        c.near(today.input.restingReference ?? 0, 1800, "eksik günün 850 kcal'i ortalamaya girmedi", tol: 0.5)
        c.check(today.result.resting.used == .healthAverage, "bugün ortalama kullanılır")
        let partial = energy.day(partialDay)
        c.check(!partial.result.healthDataComplete && partial.result.resting.used != .healthDay, "eksik okunmuş günün dinlenme değeri kullanılmadı")
        c.check(partial.result.projectedMovement >= partial.result.movement.kcal, "eksik gün hareketi tamamlandı")
        c.check(abs(partial.result.resting.formulaKcal - bmr) < 0.5, "formül ayrıca hesaplandı")
        // Adım sınıfı ve saat kaydedilir, yedekte korunur
        let past = ActivityDay.add(-3, to: .now)
        let start = ActivityDay.calendar.date(bySettingHour: 18, minute: 0, second: 0, of: past)!
        service.addActivity(kind: .volleyball, on: past, minutes: 60, intensity: .moderate, startTime: start)
        service.addSteps(1500, on: past, source: .custom, minutes: 30, category: .exercise, startTime: start)
        try ctx.save()
        let d = energy.day(past)
        c.check(d.result.steps.manualExercise == 1500 && d.result.totalSteps == 9500, "spor adımları toplamda: \(String(describing: d.result.totalSteps))")
        c.check(d.result.stepComponents.first?.status == .insideActivity, "spor adımı enerjisi voleybolun içinde")
        let file = try BackupFile.decode(try BackupService(context: ctx).makeBackup())
        c.check(file.manualSteps?.first?.category == "exercise" && file.manualSteps?.first?.startTime != nil, "yedekte sınıf ve saat")
        let other = try makeContext()
        _ = try BackupService(context: other).restore(file)
        let restored = ActivityService(context: other).steps(on: past).first
        c.check(restored?.category == .exercise && restored?.startTime != nil, "geri yüklemede sınıf ve saat")
        // Açıklama ekranı verisi
        let sections = EnergyExplainer.explain(input: d.input, result: d.result, target: d.target)
        c.check(sections.contains { $0.title == "Dinlenme enerjisi" } && sections.contains { $0.title == "Kalori hedefi" }, "Nasıl hesaplandı bölümleri")
    }

    static func catalogReplacement(_ ctx: ModelContext, _ c: Checker) throws {
        let service = WorkoutService(context: ctx)
        guard let entry = ExerciseCatalog.search("barfiks").first else { throw TestFailure("katalog boş") }
        c.check(entry.id == "pull_up", "barfiks araması pull_up bulmalı")
        let before = (try? ctx.fetchCount(FetchDescriptor<Exercise>())) ?? 0
        let ex = service.exercise(fromCatalog: entry)
        let again = service.exercise(fromCatalog: entry)
        let after = (try? ctx.fetchCount(FetchDescriptor<Exercise>())) ?? 0
        c.check(after == before + 1 && ex.exerciseId == again.exerciseId, "kütüphane hareketi bir kez eklenmeli")
        c.check(ex.equipment == .bodyweight && ex.muscleGroup == "Back" && !ex.isCustom, "kütüphane alanları aktarılmalı")
        let sim = ExerciseCatalog.similar(toId: "lat_pulldown", muscleGroup: "Back").map(\.id)
        c.check(sim.contains("pull_up"), "lat çekişe benzer hareketlerde barfiks olmalı")
    }

    static func replacementPreservesHistory(_ ctx: ModelContext, _ c: Checker) throws {
        let program = try sampleProgram(ctx)
        let service = WorkoutService(context: ctx)
        let s = service.start(day: program.days[0])
        let originalCount = s.exercises.count
        let chest = s.sortedExercises[1]
        let plannedBefore = chest.plannedSets
        let firstSet = chest.sortedSets.first { $0.kind == .working }!
        firstSet.weight = 50; firstSet.reps = 10
        c.check(service.complete(firstSet) == .completed, "ilk set tamamlanmalı")
        guard let alt = HistoryService.exercise("dumbbell_bench_press", ctx) else { throw TestFailure("alternatif yok") }
        let newSE = service.replace(chest, with: alt)

        c.check(newSE !== chest, "tamamlanmış set varken kayıt bölünmeli")
        c.check(chest.exerciseId == "machine_chest_press", "eski kayıt exercise_id'sini korumalı")
        c.check(chest.completedWorkingSets.count == 1 && chest.sets.count == 1, "eski kayıtta yalnızca tamamlanan set kalmalı")
        c.check(chest.sets.first?.weight == 50 && chest.sets.first?.reps == 10, "tamamlanan set değişmemeli")
        c.check(newSE.exerciseId == "dumbbell_bench_press", "yeni kayıt alternatif olmalı")
        c.check(newSE.replacedExerciseId == "machine_chest_press", "yerine geçtiği hareket kaydedilmeli")
        c.check(chest.plannedSets + newSE.plannedSets == plannedBefore, "planlanan setler paylaştırılmalı")
        c.check(newSE.templateEntryId == chest.templateEntryId, "program kaydı korunmalı")
        c.check(newSE.sets.allSatisfy { !$0.isCompleted && $0.reps == nil }, "yeni setler boş başlamalı")
        c.check(newSE.sortedSets.filter { $0.kind == .working }.allSatisfy { $0.weight == nil }, "dambıl geçmişi makineden ayrı olmalı")
        c.check(s.exercises.count == originalCount + 1, "hareket sayısı +1")
        let orders = s.sortedExercises.map(\.order)
        c.check(Set(orders).count == orders.count, "sıralar benzersiz olmalı: \(orders)")
        c.check(s.sortedExercises[2].uid == newSE.uid, "alternatif hemen sonra gelmeli")

        completeAll(newSE, weight: 20, reps: 10, service: service)
        service.finish(s)
        let machine = HistoryService.performances(of: "machine_chest_press", ctx)
        c.check(machine.count == 1 && machine[0].completedWorkingSets.count == 1, "makine geçmişi korunmalı")
        let db = HistoryService.performances(of: "dumbbell_bench_press", ctx)
        c.check(db.count == 1 && db[0].completedWorkingSets.count == newSE.plannedSets, "dambıl geçmişi ayrı tutulmalı")
        c.check(chest.skippedSets + newSE.skippedSets == 0, "bölünmüş hareket plan uyumunu bozmamalı")

        // Hiç set yapılmadan değişim: yerinde
        let s2 = service.start(day: program.days[0])
        let chest2 = s2.sortedExercises[1]
        let r = service.replace(chest2, with: alt)
        c.check(r === chest2 && chest2.exerciseId == "dumbbell_bench_press", "set yokken yerinde değişmeli")
        c.check(s2.exercises.count == originalCount, "yerinde değişimde hareket sayısı aynı")
        // Önceki dambıl ağırlığı hatırlanmalı
        c.check(chest2.sortedSets.filter { $0.kind == .working }.allSatisfy { $0.weight == 20 }, "alternatifin son ağırlığı")
        service.discard(s2)
    }

    // MARK: 4) Program güncelleme

    static func programUpdatePreservesHistory(_ ctx: ModelContext, _ c: Checker) throws {
        let program = try sampleProgram(ctx)
        let service = WorkoutService(context: ctx)
        let s1 = service.start(day: program.days[0])
        for se in s1.sortedExercises { completeAll(se, weight: 30, reps: 10, service: service) }
        service.finish(s1)
        let snapshot = s1.sortedExercises.map { "\($0.exerciseId):\($0.repsMin)-\($0.repsMax):\($0.plannedSets)" }
        guard let oldVersion = program.currentVersion, let oldDraft = ProgramExporter.draft(for: oldVersion, context: ctx) else {
            throw TestFailure("eski versiyon yok")
        }

        let v2 = try sampleJSON { obj in
            obj["program_version"] = 2
            obj["schema_version"] = "1.1"
            guard var workouts = obj["workouts"] as? [[String: Any]] else { return }
            workouts.removeLast()                                   // C kaldırıldı
            if var exs = workouts[0]["exercises"] as? [[String: Any]] {
                exs[0]["reps_min"] = 6; exs[0]["reps_max"] = 8         // leg_press hedefi değişti
                exs[1]["exercise_id"] = "smith_bench_press"            // hareket değişti (yeni kimlik)
                exs[1]["name"] = "Smith Bench Press"
                exs[1]["equipment"] = "smith_machine"
                workouts[0]["exercises"] = exs
            }
            obj["workouts"] = workouts
        }
        let r = ProgramSchema.validate(text: v2)
        guard let newDraft = r.draft else { throw TestFailure("v2 geçersiz: \(r.errors)") }
        let diff = ProgramDiff.compute(old: oldDraft, new: newDraft)
        c.check(!diff.isEmpty, "fark boş olmamalı")
        c.check(diff.days.contains { $0.dayId == "C" && $0.status == .removed }, "C günü kaldırıldı görünmeli")
        let aLines = diff.days.first { $0.dayId == "A" }?.lines.map(\.text).joined(separator: " | ") ?? ""
        c.check(aLines.contains("Smith Bench Press"), "yeni hareket farkta görünmeli: \(aLines)")
        c.check(aLines.contains("6-8"), "tekrar değişikliği farkta görünmeli: \(aLines)")

        try ProgramImporter(context: ctx).apply(draft: newDraft, sourceJSON: v2, mode: .update(programUID: program.uid), activate: true)
        c.check(program.versions.count == 2 && program.currentVersion?.declaredVersion == 2, "versiyonlama")
        c.check(program.sortedVersions.last?.days.count == 3, "eski versiyon arşivde eksiksiz kalmalı")
        c.check(HistoryService.finishedSessions(ctx).count == 1, "geçmiş antrenman sayısı değişmemeli")
        let after = s1.sortedExercises.map { "\($0.exerciseId):\($0.repsMin)-\($0.repsMax):\($0.plannedSets)" }
        c.check(after == snapshot, "geçmiş kayıtlar program güncellemesinden etkilenmemeli")
        c.check(HistoryService.performances(of: "machine_chest_press", ctx).count == 1, "programdan çıkan hareketin geçmişi korunmalı")
        c.check(HistoryService.lastUsedWeight(of: "leg_press", ctx) == 30, "son ağırlık korunmalı")
        c.check(program.nextDay?.dayId == "B", "rotasyon korunmalı")

        // Yeni versiyonla antrenman: hedefler yeni, ağırlık geçmişten
        let s2 = service.start(day: program.days[0])
        c.check(s2.sortedExercises[0].repsMax == 8, "yeni hedef kullanılmalı")
        c.check(s2.sortedExercises[0].sortedSets.filter { $0.kind == .working }.allSatisfy { $0.weight == 30 }, "geçmiş ağırlık")
        c.check(s2.programVersion == 2, "antrenman yeni versiyona bağlı olmalı")
        service.discard(s2)
    }

    // MARK: 5) Ev rutini

    static func homeRoutineIsolation(_ ctx: ModelContext, _ c: Checker) throws {
        let gym = try sampleProgram(ctx)
        let service = WorkoutService(context: ctx)
        let s1 = service.start(day: gym.days[0])
        completeAll(s1.sortedExercises[0], weight: 100, reps: 10, service: service)
        service.finish(s1)
        c.check(gym.nextDay?.dayId == "B", "ön koşul: sıradaki B")

        var plank = RoutineBuilderView.Item()
        plank.name = "Plank"; plank.tracking = .time; plank.sets = 3; plank.durationMin = 30; plank.durationMax = 60
        var deadBug = RoutineBuilderView.Item()
        deadBug.name = "Dead Bug"; deadBug.tracking = .reps; deadBug.perSide = true; deadBug.repsMin = 8; deadBug.repsMax = 12
        let draft = RoutineBuilderView.makeDraft(name: "Akşam core", type: .core, items: [plank, deadBug])
        let json = try ProgramDocument(draft: draft).jsonString()
        let home = try importJSON(json, ctx, activate: true)

        c.check(home.isHomeRoutine && home.routineType == "core", "ev rutini kategorisi")
        c.check(!home.isActive, "ev rutini aktif program olmamalı")
        c.check(gym.isActive, "ana program aktif kalmalı")
        c.check(ProgramImporter.activeProgram(ctx)?.uid == gym.uid, "aktif program ana program olmalı")
        let te = home.days[0].sortedExercises
        c.check(te[0].tracking == .time && te[0].durationMin == 30 && te[0].durationMax == 60, "süre hedefi")
        c.check(te[1].perSide, "taraf bazlı")

        let s2 = service.start(day: home.days[0])
        c.check(s2.isHome, "ev antrenmanı kategorisi")
        let p = s2.sortedExercises[0]
        for set in p.sortedSets { set.durationSeconds = 45; _ = service.complete(set) }
        service.finish(s2)
        c.check(gym.nextDay?.dayId == "B", "ev rutini ana rotasyonu değiştirmemeli")
        c.check(gym.lastCompletedDayId == "A", "ana programın son günü değişmemeli")
        ProgramImporter(context: ctx).setActive(home)
        c.check(!home.isActive && gym.isActive, "ev rutini aktif yapılamamalı")

        // Ev rutini dışa aktarımı şemaya uygun ve kategorisini korur
        if let v = home.currentVersion {
            let exported = ProgramExporter.json(for: v, context: ctx)
            let r = ProgramSchema.validate(text: exported)
            c.check(r.isValid && r.draft?.category == "home", "ev rutini dışa aktarımı")
        }
    }

    // MARK: 6) Birimler

    static func unitsConsistency(_ ctx: ModelContext, _ c: Checker) throws {
        AppSettings.defaults.set(WeightUnit.lb.rawValue, forKey: SettingsKey.weightUnit)
        let json = try sampleJSON { obj in
            obj["schema_version"] = "1.1"
            obj["weight_unit"] = "lb"
            if var workouts = obj["workouts"] as? [[String: Any]], var exs = workouts[0]["exercises"] as? [[String: Any]] {
                exs[0]["target_weight"] = 100
                workouts[0]["exercises"] = exs
                obj["workouts"] = workouts
            }
        }
        let program = try importJSON(json, ctx)
        let te = program.days[0].sortedExercises[0]
        c.near(te.targetWeight, 45.359237, "hedef ağırlık kg olarak saklanmalı", tol: 0.0001)
        let service = WorkoutService(context: ctx)
        let s = service.start(day: program.days[0])
        let lp = s.sortedExercises[0]
        let w = lp.sortedSets.first { $0.kind == .working }?.weight
        c.near(w, 45.359237, "geçmiş yokken hedef ağırlık ön doldurulmalı", tol: 0.0001)
        c.check(UnitFormat.weight(w ?? 0, unit: .lb) == "100 lb", "lb gösterimi: \(UnitFormat.weight(w ?? 0, unit: .lb))")
        c.check(Fmt.weight(w) == "100 lb", "Fmt seçili birimi kullanmalı: \(Fmt.weight(w))")
        c.check(AppSettings.increment(for: .machine) > 2.2 && AppSettings.increment(for: .machine) < 2.3, "lb artışı kg'a çevrilmeli (5 lb)")

        completeAll(lp, weight: w, reps: 12, service: service)
        service.finish(s)
        let advice = HistoryService.suggestion(for: lp, ctx, includeOwnSession: true)
        c.check(advice.decision == .increase, "artış önerisi")
        c.check(advice.headline.contains("100 lb") && advice.headline.contains("105 lb"), "öneri lb ile yazılmalı: \(advice.headline)")

        if let v = program.currentVersion {
            let out = ProgramExporter.json(for: v, context: ctx)
            c.check(out.contains("\"target_weight\" : 100") || out.contains("\"target_weight\":100"), "dışa aktarılan hedef ağırlık lb olmalı")
        }
        let perf = PerformanceExporter.export(days: 30, context: ctx)
        guard let obj = try JSONSerialization.jsonObject(with: Data(perf.utf8)) as? [String: Any] else { throw TestFailure("export JSON değil") }
        c.check(obj["weight_unit"] as? String == "lb", "performans dışa aktarımı birimi")
        let sessions = obj["sessions"] as? [[String: Any]] ?? []
        let firstSet = ((sessions.first?["exercises"] as? [[String: Any]])?.first?["sets"] as? [[String: Any]])?.first
        c.near(firstSet?["weight"] as? Double, 100, "dışa aktarılan set ağırlığı lb olmalı")

        // Birim değişimi kayıtlı veriyi değiştirmez
        AppSettings.defaults.set(WeightUnit.kg.rawValue, forKey: SettingsKey.weightUnit)
        c.near(lp.sortedSets.first { $0.kind == .working }?.weight, 45.359237, "birim değişince veri değişmemeli", tol: 0.0001)
        c.check(Fmt.weight(45.359237) == "45,36 kg", "kg gösterimi: \(Fmt.weight(45.359237))")
    }

    // MARK: 7) Ekipman profili

    static func equipmentProfile(_ ctx: ModelContext, _ c: Checker) throws {
        let program = try sampleProgram(ctx)
        guard let lateral = HistoryService.exercise("dumbbell_lateral_raise", ctx) else { throw TestFailure("hareket yok") }
        lateral.availableWeights = [4, 6, 8, 10, 12.5]
        lateral.seatSettings = "Bank 3"
        lateral.loadMode = .perDumbbell
        lateral.formNotes = "Dirsek hafif bükük"
        try ctx.save()

        let service = WorkoutService(context: ctx)
        let s1 = service.start(day: program.days[0])
        let lr = s1.sortedExercises.first { $0.exerciseId == "dumbbell_lateral_raise" }!
        c.check(lr.loadMode == .perDumbbell && lr.equipmentSnapshot.contains("Bank 3"), "profil antrenmana kopyalanmalı")
        completeAll(lr, weight: 8, reps: 15, service: service)
        c.near(lr.volume, 8 * 15 * 2 * Double(lr.completedWorkingSets.count), "dambıl başına hacim ×2")
        service.finish(s1)

        let s2 = service.start(day: program.days[0])
        let lr2 = s2.sortedExercises.first { $0.exerciseId == "dumbbell_lateral_raise" }!
        let a = HistoryService.suggestion(for: lr2, ctx)
        c.check(a.decision == .increase, "artış önerisi")
        c.near(a.suggestedWeight, 10, "öneri kullanılabilir bir sonraki ağırlık olmalı (8→10)")
        // Son ağırlıkta artış yoksa: tut
        lateral.availableWeights = [4, 6, 8]
        let held = HistoryService.suggestion(for: lr2, ctx)
        c.check(held.decision == .hold && !held.hasWeightChange, "daha ağır seçenek yoksa ağırlık değişmemeli")
        lateral.availableWeights = []
        lateral.incrementOverride = 1
        c.near(HistoryService.suggestion(for: lr2, ctx).suggestedWeight, 9, "harekete özel artış adımı")
        service.discard(s2)

        // Düşüş: iki antrenman üst üste alt sınırın altında
        let s3 = service.start(day: program.days[0])
        let lr3 = s3.sortedExercises.first { $0.exerciseId == "dumbbell_lateral_raise" }!
        completeAll(lr3, weight: 10, reps: 9, service: service)
        service.finish(s3)
        let s4 = service.start(day: program.days[0])
        let lr4 = s4.sortedExercises.first { $0.exerciseId == "dumbbell_lateral_raise" }!
        completeAll(lr4, weight: 10, reps: 8, service: service)
        service.finish(s4)
        let dec = HistoryService.suggestion(for: lr4, ctx, includeOwnSession: true)
        c.check(dec.decision == .decrease, "art arda hedef altı → düşüş önerisi: \(dec.decision) \(dec.headline)")
        c.check((dec.suggestedWeight ?? 99) < 10, "düşüş ağırlığı")
    }

    // MARK: 8) Süre ölçümü

    static func timingBreakdown(_ ctx: ModelContext, _ c: Checker) throws {
        let program = try sampleProgram(ctx)
        let service = WorkoutService(context: ctx)
        let s = service.start(day: program.days[0])
        let t0 = s.startedAt
        let lp = s.sortedExercises[0]
        let chest = s.sortedExercises[1]
        let lpw = lp.sortedSets.filter { $0.kind == .working }
        func done(_ set: SetEntry, start: TimeInterval?, end: TimeInterval) {
            set.weight = 50; set.reps = 10
            if let start { service.startSet(set, at: t0.addingTimeInterval(start)) }
            _ = service.complete(set, at: t0.addingTimeInterval(end))
        }
        done(lpw[0], start: 60, end: 90)        // set 30 sn
        done(lpw[1], start: 180, end: 210)      // dinlenme 90, set 30
        done(chest.sortedSets[0], start: 330, end: 370) // geçiş 120, set 40
        done(chest.sortedSets[1], start: nil, end: 500) // ölçülmemiş aralık 130
        service.finish(s, at: t0.addingTimeInterval(600))
        let t = s.timing
        c.near(t.setTime, 100, "ölçülen set süresi")
        c.check(t.measuredSetCount == 3, "ölçülen set sayısı")
        c.near(t.rest, 90, "ölçülen dinlenme")
        c.check(t.restCount == 1, "dinlenme sayısı")
        c.near(t.transition, 120, "geçiş süresi")
        c.near(t.unmeasured, 130, "ölçülmeyen aralık ayrı tutulmalı")
        c.near(s.averageRest, 90, "ortalama dinlenme yalnızca ölçülenden")
        c.near(t.total, 600, "toplam")

        // Eski tip kayıt (başlangıç yok): ölçülmüş gibi gösterilmemeli
        let s2 = service.start(day: program.days[0])
        completeAll(s2.sortedExercises[0], weight: 50, reps: 10, service: service)
        service.finish(s2)
        c.check(!s2.timing.hasMeasurements && s2.averageRest == nil, "başlangıçsız kayıtta dinlenme ölçülmüş sayılmamalı")
    }

    // MARK: 9) Dinlenme sayacı

    static func restTimerPersistence(_ ctx: ModelContext, _ c: Checker) throws {
        let suite = "SporTakip.tests.\(UUID().uuidString)"
        guard let d = UserDefaults(suiteName: suite) else { throw TestFailure("suite yok") }
        defer { d.removePersistentDomain(forName: suite) }
        let now = Date()
        let t1 = RestTimer(defaults: d, sideEffects: false, now: now)
        t1.start(seconds: 90, label: "Leg Press", now: now)
        let t2 = RestTimer(defaults: d, sideEffects: false, now: now.addingTimeInterval(30))
        c.check(t2.isRunning, "yeniden açılışta sayaç geri yüklenmeli")
        c.check(t2.label == "Leg Press" && t2.totalSeconds == 90, "etiket ve toplam süre")
        c.check(t2.remaining(at: now.addingTimeInterval(30)) == 60, "kalan süre: \(t2.remaining(at: now.addingTimeInterval(30)))")
        t1.skip()
        t2.skip()
        let t3 = RestTimer(defaults: d, sideEffects: false, now: now)
        c.check(!t3.isRunning, "atlanan sayaç geri gelmemeli")
        t3.start(seconds: 10, label: "x", now: now.addingTimeInterval(-60))
        let t4 = RestTimer(defaults: d, sideEffects: false, now: now)
        c.check(!t4.isRunning, "süresi dolan sayaç geri yüklenmemeli")
        c.check(d.object(forKey: RestTimer.Key.endDate) == nil, "süresi dolan kayıt temizlenmeli")
    }

    // MARK: 10) Yedek v2

    static func backupRoundtrip(_ ctx: ModelContext, _ c: Checker) throws {
        let program = try sampleProgram(ctx)
        guard let lp = HistoryService.exercise("leg_press", ctx) else { throw TestFailure("leg press yok") }
        lp.seatSettings = "Koltuk 5"; lp.availableWeights = [90, 100, 110]; lp.incrementOverride = 5
        lp.loadMode = .total; lp.formNotes = "Dizler içe çökmesin"
        // Hareket fotoğrafı: büyük görsel küçültülüp saklanır ve yedekte korunur
        let big = UIGraphicsImageRenderer(size: CGSize(width: 1600, height: 1200)).image { ctx in
            UIColor.systemBlue.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 1600, height: 1200))
        }
        let prepared = ExerciseImageProcessing.prepare(big.pngData() ?? Data())
        let preparedSize = prepared.flatMap(UIImage.init(data:))?.size ?? .zero
        c.check(preparedSize.width <= 800 && preparedSize.height <= 600 && preparedSize.width > 0, "fotoğraf küçültülmeli: \(preparedSize)")
        lp.imageData = prepared
        let service = WorkoutService(context: ctx)
        let s = service.start(day: program.days[0])
        let se = s.sortedExercises[0]
        se.perSide = true
        let set = se.sortedSets.first { $0.kind == .working }!
        set.weight = 100; set.repsLeft = 10; set.repsRight = 9
        service.startSet(set, at: s.startedAt.addingTimeInterval(10))
        _ = service.complete(set, at: s.startedAt.addingTimeInterval(40))
        service.finish(s)
        var routine = RoutineBuilderView.Item(); routine.name = "Kedi-deve"; routine.tracking = .time
        _ = try importJSON(try ProgramDocument(draft: RoutineBuilderView.makeDraft(name: "Mobilite", type: .mobility, items: [routine])).jsonString(), ctx)
        try ctx.save()

        let data = try BackupService(context: ctx).makeBackup()
        let file = try BackupFile.decode(data)
        c.check(file.formatVersion == BackupFile.currentFormatVersion, "format sürümü")
        let other = try makeContext()
        let summary = try BackupService(context: other).restore(file)
        c.check(summary.programs == 2 && summary.sessions == 1, "geri yükleme sayıları: \(summary)")
        let lp2 = HistoryService.exercise("leg_press", other)
        c.check(lp2?.seatSettings == "Koltuk 5" && lp2?.availableWeights == [90, 100, 110] && lp2?.incrementOverride == 5, "ekipman profili")
        c.check(lp2?.formNotes == "Dizler içe çökmesin", "form notu")
        c.check(lp2?.imageData != nil && lp2?.imageData == prepared, "hareket fotoğrafı yedekte korunur")
        c.check(HistoryService.exercise("machine_chest_press", other)?.imageData == nil, "fotoğrafsız hareket nil kalır")
        let se2 = HistoryService.performances(of: "leg_press", other).first
        let set2 = se2?.sortedSets.first { $0.isCompleted }
        c.check(se2?.perSide == true && set2?.repsLeft == 10 && set2?.repsRight == 9, "taraf bazlı set")
        c.check(set2?.startedAt != nil && se2?.equipmentSnapshot.contains("Koltuk 5") == true, "set başlangıcı ve ekipman kopyası")
        let home = ProgramImporter(context: other).programs().first { $0.isHomeRoutine }
        c.check(home?.routineType == "mobility" && home?.days.first?.sortedExercises.first?.tracking == .time, "ev rutini")

        // v1 yedekleri okunmaya devam eder
        var v1 = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        v1["formatVersion"] = 1
        if var exs = v1["exercises"] as? [[String: Any]] {
            for i in exs.indices { exs[i].removeValue(forKey: "seatSettings"); exs[i].removeValue(forKey: "availableWeights") }
            v1["exercises"] = exs
        }
        let v1File = try BackupFile.decode(try JSONSerialization.data(withJSONObject: v1))
        let third = try makeContext()
        _ = try BackupService(context: third).restore(v1File)
        c.check(HistoryService.exercise("leg_press", third)?.availableWeights == [], "v1 yedekte varsayılanlar")
    }

    // MARK: 11) Performans dışa aktarımı

    static func performanceExport(_ ctx: ModelContext, _ c: Checker) throws {
        let program = try sampleProgram(ctx)
        HistoryService.exercise("leg_press", ctx)?.seatSettings = "Koltuk 4"
        let service = WorkoutService(context: ctx)
        let s = service.start(day: program.days[0])
        let lp = s.sortedExercises[0]
        let w = lp.sortedSets.filter { $0.kind == .working }
        w[0].weight = 100; w[0].reps = 12
        service.startSet(w[0], at: s.startedAt.addingTimeInterval(30))
        _ = service.complete(w[0], at: s.startedAt.addingTimeInterval(60))
        w[1].weight = 100; w[1].reps = 11
        service.startSet(w[1], at: s.startedAt.addingTimeInterval(150))
        _ = service.complete(w[1], at: s.startedAt.addingTimeInterval(180))
        service.finish(s, at: s.startedAt.addingTimeInterval(1200))

        let text = PerformanceExporter.export(days: 30, context: ctx)
        guard let obj = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { throw TestFailure("JSON değil") }
        c.check(obj["schema_version"] as? String == "1.3", "şema sürümü")
        c.check(obj["daily_activity"] == nil && obj["profile"] == nil, "sağlık verisi varsayılan olarak dışa aktarılmaz")
        guard let sess = (obj["sessions"] as? [[String: Any]])?.first else { throw TestFailure("oturum yok") }
        let timing = sess["timing"] as? [String: Any]
        c.check(timing?["measured_rest_seconds"] as? Int == 90, "ölçülen dinlenme: \(String(describing: timing?["measured_rest_seconds"]))")
        c.check(timing?["measured_set_seconds"] as? Int == 60, "ölçülen set süresi")
        c.check((sess["skipped_sets"] as? Int ?? 0) > 0, "atlanan setler")
        c.check(sess["planned_sets"] as? Int == program.days[0].exercises.reduce(0) { $0 + $1.sets }, "planlanan setler")
        let exs = sess["exercises"] as? [[String: Any]] ?? []
        let lpRow = exs.first { $0["exercise_id"] as? String == "leg_press" }
        let eq = lpRow?["equipment"] as? [String: Any]
        c.check(eq?["seat_settings"] as? String == "Koltuk 4", "ekipman ayarı dışa aktarılmalı")
        c.check(lpRow?["skipped_sets"] as? Int == 1, "hareket bazında atlanan set")
        let sets = lpRow?["sets"] as? [[String: Any]] ?? []
        c.check(sets.contains { $0["set_seconds"] as? Int == 30 }, "set süresi")
        c.check(sets.contains { $0["rest_before_seconds"] as? Int == 90 }, "set öncesi dinlenme")
        let summary = (obj["exercise_summaries"] as? [[String: Any]])?.first { $0["exercise_id"] as? String == "leg_press" }
        c.check(summary?["progression_decision"] as? String != nil, "ilerleme kararı")
        c.check((summary?["progression_reasons"] as? [String])?.isEmpty == false, "ilerleme gerekçeleri")
    }

    static func sessionExport(_ ctx: ModelContext, _ c: Checker) throws {
        let program = try sampleProgram(ctx)
        let service = WorkoutService(context: ctx)
        // 1. antrenman: 100 × 10, 100 × 9
        let s1 = service.start(day: program.days[0])
        let w1 = s1.sortedExercises[0].sortedSets.filter { $0.kind == .working }
        w1[0].weight = 100; w1[0].reps = 10; _ = service.complete(w1[0])
        w1[1].weight = 100; w1[1].reps = 9; _ = service.complete(w1[1])
        service.finish(s1, at: s1.startedAt.addingTimeInterval(1800))
        s1.startedAt = s1.startedAt.addingTimeInterval(-3 * 86400); s1.endedAt = s1.startedAt.addingTimeInterval(1800)
        // 2. antrenman (aynı gün A): 105 × 10, 105 × 8, not
        let s2 = service.start(day: program.days[0])
        let ex2 = s2.sortedExercises[0]
        let w2 = ex2.sortedSets.filter { $0.kind == .working }
        w2[0].weight = 105; w2[0].reps = 10; w2[0].rir = 1; _ = service.complete(w2[0])
        w2[1].weight = 105; w2[1].reps = 8; _ = service.complete(w2[1])
        s2.notes = "Diz biraz ağrıdı, \"dikkat\""
        service.finish(s2, at: s2.startedAt.addingTimeInterval(1500))
        _ = Persistence.save(ctx)

        guard let obj = try JSONSerialization.jsonObject(with: Data(SessionExporter.json(s2, context: ctx).utf8)) as? [String: Any]
        else { throw TestFailure("JSON değil") }
        c.check(obj["export_type"] as? String == "single_session", "dışa aktarım türü")
        c.check(obj["daily_activity"] == nil && obj["profile"] == nil, "sağlık verisi yok")
        c.check(obj["notes"] as? String == "Diz biraz ağrıdı, \"dikkat\"", "not dışa aktarılır")
        let sess = obj["session"] as? [String: Any]
        c.check((sess?["exercises"] as? [[String: Any]])?.count == s2.exercises.count, "bütün hareketler")
        let totals = obj["totals"] as? [String: Any]
        c.check(totals?["working_sets"] as? Int == 2 && totals?["total_reps"] as? Int == 18, "toplamlar: \(String(describing: totals))")
        let an = (obj["exercise_analysis"] as? [[String: Any]])?.first { $0["exercise_id"] as? String == ex2.exerciseId }
        c.check(an?["previous_date"] as? String != nil, "önceki kayıt tarihi")
        c.check((an?["previous_sets"] as? [[String: Any]])?.count == 2, "önceki setler")
        c.near(an?["estimated_1rm"] as? Double, 140, "tahmini 1RM (105×10)", tol: 0.11)
        c.near(an?["previous_estimated_1rm"] as? Double, 133.3, "önceki 1RM (100×10)", tol: 0.11)
        c.check(an?["is_estimated_1rm_record"] as? Bool == true, "1RM rekoru")
        c.check(an?["next_decision"] as? String != nil, "sonraki öneri")
        // Önceki antrenmanın dışa aktarımı sonraki antrenmanı "önceki" saymamalı
        let old = try JSONSerialization.jsonObject(with: Data(SessionExporter.json(s1, context: ctx).utf8)) as? [String: Any]
        let oldAn = (old?["exercise_analysis"] as? [[String: Any]])?.first { $0["exercise_id"] as? String == ex2.exerciseId }
        c.check(oldAn?["previous_date"] == nil, "ilk antrenmanda önceki kayıt olmamalı")

        let csv = SessionExporter.export(s2, format: .csv, context: ctx)
        let lines = csv.split(separator: "\n")
        c.check(lines.first?.hasPrefix("date,workout,exercise_order") == true, "CSV başlığı")
        c.check(lines.count == 1 + s2.exercises.reduce(0) { $0 + $1.sets.count }, "CSV satır sayısı: \(lines.count)")
        c.check(lines.contains { $0.contains(",105,kg,10,") }, "CSV set satırı")
        let gpt = SessionExporter.export(s2, format: .chatgpt, context: ctx)
        c.check(gpt.hasPrefix("Aşağıda") && gpt.contains("\"single_session\""), "ChatGPT metni")
        c.check(SessionExporter.fileName(s2, format: .csv).hasSuffix(".csv"), "dosya adı")
    }

    // MARK: 12) Manuel adımlar

    static func healthDay(_ ctx: ModelContext, _ day: Date, steps: Double?, active: Double?, resting: Double? = nil,
                          workouts: [HKWorkoutInfo] = []) {
        let row = HealthKitService.row(for: ActivityDay.key(day), date: day, context: ctx)
        row.hkSteps = steps; row.hkActiveEnergy = active; row.hkRestingEnergy = resting; row.hkWorkouts = workouts
        row.lastSyncedAt = .now
    }

    static func manualStepsPastDay(_ ctx: ModelContext, _ c: Checker) throws {
        let service = ActivityService(context: ctx)
        let past = ActivityDay.add(-3, to: .now)
        service.profile.healthKitEnabled = true
        healthDay(ctx, past, steps: 6200, active: 280)
        let e1 = service.addSteps(1000, on: past, source: .quick)
        service.addSteps(500, on: past, source: .quick)
        try ctx.save()
        let energy = EnergyCalculationService(context: ctx)
        var d = energy.day(past)
        c.check(d.manualStepTotal == 1500 && d.result.totalSteps == 7700, "6200 + 1500 = 7700: \(String(describing: d.result.totalSteps))")
        c.check(d.phase == .complete && d.result.method == .health, "geçmiş gün tam ve Health yöntemi")
        c.check(energy.day(.now).manualStepTotal == 0, "geçmiş güne eklenen adım bugüne yansımamalı")
        if let e1 { service.updateSteps(e1, steps: 2000, note: "telefonsuz yürüyüş") }
        d = energy.day(past)
        c.check(d.manualStepTotal == 2500 && d.manualSteps.contains { $0.note == "telefonsuz yürüyüş" }, "düzenleme")
        if let e = d.manualSteps.first { service.deleteSteps(e) }
        d = energy.day(past)
        c.check(d.manualSteps.count == 1, "silme")
        let fromDuration = EnergyMath.stepsFromWalking(minutes: 20, intensity: .moderate)
        service.addSteps(fromDuration, on: past, source: .duration, minutes: 20)
        c.check(energy.day(past).manualSteps.contains { $0.source == .duration && $0.minutes == 20 && $0.steps == 2100 }, "süreden adım")
        // Health kapatılırsa önbellek hesaba girmez ama manuel adımlar kalır
        service.profile.healthKitEnabled = false
        let off = energy.day(past)
        c.check(off.input.hkSteps == nil && off.result.method == .profile && off.manualStepTotal > 0, "Health kapalı → manuel kayıtlarla çalışır")
    }

    // MARK: 13) Geçmiş tarihli ve planlanan aktivite

    static func pastAndPlannedActivities(_ ctx: ModelContext, _ c: Checker) throws {
        let service = ActivityService(context: ctx)
        let past = ActivityDay.add(-2, to: .now)
        service.addActivity(kind: .volleyball, on: past, minutes: 90, intensity: .moderate)
        service.addActivity(kind: .football, on: past, minutes: 60, intensity: .moderate, isPlanned: true)
        let energy = EnergyCalculationService(context: ctx)
        let d = energy.day(past)
        c.check(d.activities.count == 2, "geçmiş güne kaydedildi")
        c.near(d.result.exerciseKcal, EnergyMath.netKcal(met: 4, weightKg: 80, minutes: 90), "yalnızca yapılan voleybol sayılır", tol: 0.5)
        c.check(energy.day(.now).activities.isEmpty, "bugüne yansımamalı")
        // Bugün: plan öngörüye eklenir
        let base = energy.day(.now).result.tdee
        let plan = service.addActivity(kind: .volleyball, on: .now, minutes: 60, intensity: .moderate, isPlanned: true)
        let withPlan = energy.day(.now)
        c.check(withPlan.result.isProjection && withPlan.result.activities.first?.status == .planned, "plan öngörüde")
        c.near(withPlan.result.tdee - base, 240 * 1.1, "plan TDEE'ye eklenir (+TEF)", tol: 1)
        service.markDone(plan)
        c.check(energy.day(.now).result.activities.first?.status == .counted, "yapıldı olarak işaretlendi")
        // Gelecek gün planı
        let tomorrow = ActivityDay.add(1, to: .now)
        service.addActivity(kind: .football, on: tomorrow, minutes: 60, intensity: .high, isPlanned: true)
        let t = energy.day(tomorrow)
        c.check(t.phase == .future && t.result.activities.first?.status == .planned, "yarın için plan")
        let w = energy.weekly(endingAt: .now)
        c.check(w.days == 7 && w.trainingDays >= 2 && w.averageTarget > 0, "haftalık ortalama: \(w.days) gün, \(w.trainingDays) spor")
    }

    // MARK: 14) Antrenman → aktivite kaydı

    static func workoutActivityRecord(_ ctx: ModelContext, _ c: Checker) throws {
        let program = try sampleProgram(ctx)
        let ws = WorkoutService(context: ctx)
        let s = ws.start(day: program.days[0])
        s.startedAt = Date.now.addingTimeInterval(-3600)
        var t = s.startedAt.addingTimeInterval(60)
        for se in s.sortedExercises {
            for set in se.sortedSets where set.kind == .working {
                set.weight = 50; set.reps = 10; set.rir = 2
                ws.startSet(set, at: t)
                _ = ws.complete(set, at: t.addingTimeInterval(40))
                t = t.addingTimeInterval(150)
            }
        }
        ws.finish(s, at: t)
        let all = { (try? ctx.fetch(FetchDescriptor<ManualActivity>())) ?? [] }
        guard let rec = all().first else { throw TestFailure("aktivite kaydı oluşmadı") }
        c.check(all().count == 1 && rec.isFromWorkout && rec.kind == .strength && rec.sessionUID == s.uid, "otomatik kayıt")
        c.check((rec.estimatedKcal ?? 0) > 0 && rec.estimateNote.contains("tahmin"), "tahmini kcal ve açıklama")
        c.check(rec.intensity == .moderate, "RIR 2 → orta yoğunluk")
        // Hacimden bağımsız: ağırlıkları değiştirip yeniden senkronlamak sonucu değiştirmez
        let before = rec.estimatedKcal
        for set in s.completedWorkingSets { set.weight = 200 }
        ActivityService(context: ctx).syncWorkout(s)
        c.check(rec.estimatedKcal == before, "kaldırılan hacim tahmini değiştirmemeli")
        // Elle düzeltme korunur
        rec.kcalOverride = 123
        ActivityService(context: ctx).syncWorkout(s)
        ActivityService(context: ctx).backfillWorkouts()
        c.check(all().count == 1 && all().first?.kcalOverride == 123, "elle düzeltme korunur, kopya oluşmaz")
        let day = EnergyCalculationService(context: ctx).day(.now)
        c.check(day.result.activities.contains { $0.kcal == 123 && $0.status == .counted }, "düzeltilmiş değer hesapta")
        // Antrenman silinirse enerji kaydı da kalkar
        ctx.delete(s)
        try ctx.save()
        ActivityService(context: ctx).backfillWorkouts()
        c.check(all().isEmpty, "silinen antrenmanın kaydı kaldırılmalı")
    }

    // MARK: 15) Eksik Apple Health verisi

    static func missingHealthData(_ ctx: ModelContext, _ c: Checker) throws {
        let service = ActivityService(context: ctx)
        service.profile.healthKitEnabled = true
        let past = ActivityDay.add(-1, to: .now)
        let energy = EnergyCalculationService(context: ctx)
        let none = energy.day(past)
        c.check(none.result.method == .profile && none.result.totalSteps == nil, "Health kaydı yok → profil tahmini, adım nil")
        healthDay(ctx, past, steps: nil, active: nil)
        let empty = energy.day(past)
        c.check(empty.result.method == .profile && empty.input.hkSteps == nil, "boş Health satırı sıfır sayılmaz")
        let bmr = EnergyMath.bmr(weightKg: 80, heightCm: 177, age: 30, sex: .male)
        c.near(empty.result.tdee, bmr * 1.1 * 1.1, "BMR × yaşam × TEF", tol: 1)
        c.check(Double(empty.target.recommended) >= bmr, "hedef BMR altına inmez")
        healthDay(ctx, past, steps: 8000, active: nil)
        c.check(energy.day(past).result.method == .steps, "yalnızca adım → adım yöntemi")
    }

    // MARK: 16) Health antrenmanı + manuel kayıt

    static func healthDuplicate(_ ctx: ModelContext, _ c: Checker) throws {
        let service = ActivityService(context: ctx)
        service.profile.healthKitEnabled = true
        let past = ActivityDay.add(-1, to: .now)
        let cal = ActivityDay.calendar
        let start = cal.date(bySettingHour: 19, minute: 0, second: 0, of: past)!
        healthDay(ctx, past, steps: 12000, active: 900, workouts: [
            HKWorkoutInfo(id: "w1", kind: .volleyball, name: "Voleybol", start: start, end: start.addingTimeInterval(5400), activeKcal: 350)])
        service.addActivity(kind: .volleyball, on: past, minutes: 90, intensity: .moderate, startTime: start.addingTimeInterval(600))
        let d = EnergyCalculationService(context: ctx).day(past)
        let manual = d.result.activities.first { !$0.id.hasPrefix("hk-") }
        c.check(manual?.status == .excluded, "manuel voleybol eşleşti → hariç")
        let bmr = EnergyMath.bmr(weightKg: 80, heightCm: 177, age: 30, sex: .male)
        c.near(d.result.tdee, (bmr + 900) * 1.1, "aktif enerji bir kez sayılır", tol: 1)
    }

    // MARK: 17) Yedek v3

    static func activityBackup(_ ctx: ModelContext, _ c: Checker) throws {
        let service = ActivityService(context: ctx)
        let p = service.profile
        p.weightKg = 81; p.goalRaw = FitnessGoal.fatLoss.rawValue; p.calorieAdjustment = 100; p.healthKitEnabled = true
        p.favoriteKinds = [.volleyball, .tennis]
        let past = ActivityDay.add(-5, to: .now)
        service.addSteps(1500, on: past, source: .quick, note: "x")
        let a = service.addActivity(kind: .volleyball, on: past, minutes: 90, intensity: .high, deviceWorn: true)
        a.kcalOverride = 400
        healthDay(ctx, past, steps: 5000, active: 300)
        try ctx.save()
        let file = try BackupFile.decode(try BackupService(context: ctx).makeBackup())
        c.check(file.formatVersion == 3 && file.profile?.goal == "fatLoss" && file.manualSteps?.count == 1 && file.activities?.count == 1, "v3 içerik")
        let other = try makeContext()
        let sum = try BackupService(context: other).restore(file)
        c.check(sum.activities == 1 && sum.manualSteps == 1, "özet")
        let p2 = ActivityService.profile(other)
        c.check(p2.weightKg == 81 && p2.goal == .fatLoss && p2.calorieAdjustment == 100 && p2.favoriteKinds == [.volleyball, .tennis], "profil geri geldi")
        let acts = (try? other.fetch(FetchDescriptor<ManualActivity>())) ?? []
        c.check(acts.first?.kcalOverride == 400 && acts.first?.deviceWorn == true && acts.first?.intensity == .high, "aktivite alanları")
        c.check(((try? other.fetch(FetchDescriptor<DailyActivity>())) ?? []).isEmpty, "Apple Health önbelleği yedeğe yazılmaz")
        c.check(ActivityService(context: other).steps(on: past).first?.steps == 1500, "manuel adım geçmiş günde")
        // Eski (v2) yedek, mevcut aktivite verisini silmez
        var v2 = try JSONSerialization.jsonObject(with: try BackupService(context: ctx).makeBackup()) as? [String: Any] ?? [:]
        v2["formatVersion"] = 2
        v2.removeValue(forKey: "profile"); v2.removeValue(forKey: "manualSteps"); v2.removeValue(forKey: "activities")
        _ = try BackupService(context: other).restore(try BackupFile.decode(try JSONSerialization.data(withJSONObject: v2)))
        c.check(((try? other.fetch(FetchDescriptor<ManualActivity>())) ?? []).count == 1 && ActivityService.profile(other).goal == .fatLoss,
                "v2 yedeği aktivite verisini korur")
    }

    // MARK: 19) Haftalık rapor

    static func weeklyEnergyReport(_ ctx: ModelContext, _ c: Checker) throws {
        let service = ActivityService(context: ctx)
        service.profile.healthKitEnabled = true
        let lastWeek = ActivityDay.add(-7, to: CalendarHelper.startOfWeek(.now))
        for i in 0..<7 {
            let d = ActivityDay.add(i, to: lastWeek)
            healthDay(ctx, d, steps: 6000 + Double(i) * 500, active: i == 3 ? nil : 350)
            if i % 2 == 0 { service.addActivity(kind: .volleyball, on: d, minutes: 60, intensity: .moderate) }
        }
        // Planlanıp yapılmayan aktivite sayılmaz
        service.addActivity(kind: .football, on: ActivityDay.add(1, to: lastWeek), minutes: 60, intensity: .high, isPlanned: true)
        try ctx.save()
        let energy = EnergyCalculationService(context: ctx)
        let r = energy.weeklyReport(weekOf: lastWeek)
        c.check(r.analyzedDays == 7 && r.isWeekComplete, "geçen hafta 7 tam gün: \(r.analyzedDays)")
        c.check(r.trainingDays == 4 && r.restDays == 3, "spor günleri: \(r.trainingDays)")
        c.check(r.minutesByKind.count == 1 && r.totalActivityMinutes == 240, "yalnızca yapılan voleybol: \(r.totalActivityMinutes)")
        c.check(r.healthDays == 6, "Health enerjisi olmayan gün tahminle: \(r.healthDays)")
        c.check((r.averageTrainingDayTDEE ?? 0) > (r.averageRestDayTDEE ?? 0), "antrenman günü harcaması daha yüksek")
        c.check(r.nextWeekTarget != nil && (r.nextWeekTarget?.recommended ?? 0) < Int(r.averageTDEE ?? 0), "gelecek hafta önerisi (açık)")
        let text = WeeklyReportBuilder.text(r, goal: .recomp, dayFormatter: Fmt.day)
        c.check(text.contains("Ortalama günlük harcama") && text.contains("Voleybol"), "paylaşılabilir metin")
        // Bu hafta: bugün ve gelecek günler ortalamaya girmez
        let now = energy.weeklyReport(weekOf: .now)
        let elapsed = ActivityDay.calendar.dateComponents([.day], from: CalendarHelper.startOfWeek(.now), to: ActivityDay.start(.now)).day ?? 0
        c.check(now.analyzedDays == elapsed && !now.isWeekComplete, "bu hafta yalnızca tamamlanan günler: \(now.analyzedDays)/\(elapsed)")
        c.check(now.previousAverageTDEE != nil, "önceki haftayla karşılaştırma")
    }

    // MARK: 18) Dışa aktarım

    static func activityExport(_ ctx: ModelContext, _ c: Checker) throws {
        let service = ActivityService(context: ctx)
        service.profile.healthKitEnabled = true
        let past = ActivityDay.add(-1, to: .now)
        healthDay(ctx, past, steps: 6200, active: 280)
        service.addSteps(1500, on: past, source: .quick)
        service.addActivity(kind: .core, on: past, minutes: 60, intensity: .moderate)
        ctx.insert(BodyMeasurement(date: past, bodyWeight: 80.4, waist: 92.5))
        try ctx.save()
        let text = PerformanceExporter.export(days: 7, context: ctx, includeActivity: true)
        guard let obj = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { throw TestFailure("JSON değil") }
        let profile = obj["profile"] as? [String: Any]
        c.check(profile?["height_cm"] as? Double == 177 && profile?["goal"] as? String == "recomp", "profil")
        let days = obj["daily_activity"] as? [[String: Any]] ?? []
        c.check(days.count == 7, "7 gün: \(days.count)")
        let key = ActivityDay.key(past)
        let row = days.first { $0["date"] as? String == key }
        c.check(row?["health_steps"] as? Int == 6200 && row?["manual_steps_estimated"] as? Int == 1500 && row?["total_steps_estimated"] as? Int == 7700, "adımlar ayrı")
        c.check((row?["activities"] as? [[String: Any]])?.first?["minutes"] as? Int == 60, "aktivite süresi")
        c.check((row?["estimated_tdee_kcal"] as? Int ?? 0) > 2000 && (row?["calorie_target_kcal"] as? Int ?? 0) > 1500, "enerji ve hedef")
        c.check(row?["body_weight_kg"] as? Double == 80.4 && row?["waist_cm"] as? Double == 92.5, "kilo ve bel")
        c.check(row?["energy_method"] as? String == "health", "yöntem")
        let empty = days.first { $0["date"] as? String == ActivityDay.key(ActivityDay.add(-3, to: .now)) }
        c.check(empty?["health_steps"] == nil || empty?["health_steps"] is NSNull, "eksik Health verisi 0 yazılmaz")
        c.check((obj["weekly_averages"] as? [[String: Any]])?.isEmpty == false, "haftalık ortalamalar")
        let model = obj["energy_model"] as? [String: Any]
        c.check((model?["data_sources"] as? [String])?.isEmpty == false && (model?["note"] as? String)?.contains("tahmin") == true, "kaynaklar")
    }
}

// MARK: - Gerçek veritabanı migrasyon kontrolü

/// CI önce ESKİ sürümü (şema v1) kurup duman testini çalıştırır, sonra bu sürümü üzerine kurar.
/// Burada eski verinin yeni şemayla eksiksiz okunduğu ve yeni alanların varsayılan aldığı doğrulanır.
@MainActor
enum MigrationCheck {
    static func run(context ctx: ModelContext) {
        let c = Checker("migrasyon")
        let sessions = HistoryService.allSessions(ctx)
        c.check(sessions.count == 2, "antrenman sayısı: \(sessions.count)")
        c.check(sessions.allSatisfy { $0.isFinished && $0.category == "gym" }, "eski antrenmanlar gym kategorisinde ve bitmiş olmalı")
        let lp = HistoryService.performances(of: "leg_press", ctx)
        c.check(lp.count == 1, "leg press geçmişi: \(lp.count)")
        let sets = lp.first?.completedWorkingSets ?? []
        c.check(sets.count == 3 && sets.allSatisfy { $0.weight == 100 && $0.reps == 12 }, "leg press setleri")
        c.check(sets.allSatisfy { $0.startedAt == nil && $0.durationSeconds == nil && $0.repsLeft == nil }, "yeni set alanları boş olmalı")
        c.check(lp.first?.tracking == .reps && lp.first?.perSide == false && lp.first?.loadMode == .total, "yeni hareket alanları varsayılan")
        c.check(sessions.allSatisfy { !$0.timing.hasMeasurements && $0.averageRest == nil }, "eski kayıtlar ölçülmüş süre gibi gösterilmemeli")
        let program = ProgramImporter(context: ctx).program(withProgramId: "full_body_abc")
        c.check(program != nil, "program yok")
        c.check(program?.versions.count == 2 && program?.currentVersion?.declaredVersion == 2, "versiyonlar")
        c.check(program?.category == "gym" && program?.isActive == true, "program kategorisi/aktifliği")
        c.check(program?.nextDay?.dayId == "A", "rotasyon: \(program?.nextDay?.dayId ?? "-")")
        c.check(ProgramImporter.activeProgram(ctx)?.programId == "full_body_abc", "aktif program bulunmalı")
        c.check(HistoryService.exercise("leg_press", ctx)?.availableWeights == [], "ekipman profili varsayılanı")
        c.check(HistoryService.exercise("leg_press", ctx)?.imageData == nil, "fotoğraf alanı varsayılan nil")
        let measurements = (try? ctx.fetch(FetchDescriptor<BodyMeasurement>())) ?? []
        c.check(measurements.count == 1 && measurements.first?.bodyWeight == 82.5, "vücut ölçüsü")

        // Yeni sürüm eski veri üzerinde çalışabilmeli: öneri, yeni antrenman, yedek
        if let program, let day = program.nextDay {
            let service = WorkoutService(context: ctx)
            let s = service.start(day: day)
            let lpNew = s.sortedExercises.first { $0.exerciseId == "leg_press" }
            c.check(lpNew?.sortedSets.filter { $0.kind == .working }.allSatisfy { $0.weight == 100 } == true, "eski ağırlık hatırlanmalı")
            if let lpNew {
                let a = HistoryService.suggestion(for: lpNew, ctx)
                c.check(a.decision == .increase, "eski geçmişle öneri: \(a.headline)")
            }
            service.discard(s)
        }
        do {
            let file = try BackupFile.decode(try BackupService(context: ctx).makeBackup())
            c.check(file.sessions.count == 2, "yedek")
        } catch {
            c.failures.append("yedek hatası: \(error)")
        }
        // Aktivite modülü: profil oluşturulur, eski antrenmanlardan aktivite kaydı üretilir, eski veri bozulmaz
        let profile = ActivityService.profile(ctx)
        c.check(profile.heightCm == 177 && profile.goal == .recomp && profile.occupation == .desk && !profile.healthKitEnabled, "başlangıç profili")
        ActivityService(context: ctx).backfillWorkouts(days: 3650)
        let records = (try? ctx.fetch(FetchDescriptor<ManualActivity>())) ?? []
        c.check(records.count == 2 && records.allSatisfy { $0.isFromWorkout && $0.kind == .strength && $0.estimatedKcal != nil },
                "eski antrenmanlardan aktivite kaydı: \(records.count)")
        let energy = EnergyCalculationService(context: ctx).day(.now)
        c.check(energy.result.method == .profile && energy.target.recommended > 1500, "enerji hesabı eski veriyle çalışmalı")
        c.check(abs(EnergyCalculationService(context: ctx).weightKg(on: .now) - 82.5) < 0.01, "kilo eski ölçümden alınmalı")
        c.check(HistoryService.allSessions(ctx).count == 2, "kontrol sonrası veri değişmemeli")
        SmokeTest.write(c.failures.isEmpty ? "OK" : "FAIL\n" + c.failures.joined(separator: "\n"), to: "migration_result.txt")
    }
}
#endif

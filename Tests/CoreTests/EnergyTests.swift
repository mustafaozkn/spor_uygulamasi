import Foundation

// Günlük aktivite ve enerji modülü testleri
func runEnergyTests() {
    let p = ProfileData.initial
    let cal = CalendarHelper.calendar
    let day = cal.date(from: DateComponents(year: 2026, month: 6, day: 10))!
    func at(_ h: Int, _ m: Int = 0) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: day)! }
    func near(_ a: Double, _ b: Double, _ tol: Double = 0.5) -> Bool { abs(a - b) <= tol }

    // --- BMR ve temel formüller
    let bmr = EnergyMath.bmr(weightKg: 80, heightCm: 177, age: 30, sex: .male)
    check(near(bmr, 1761.25, 0.01), "Mifflin erkek 1761.25 (\(bmr))")
    check(near(EnergyMath.bmr(weightKg: 60, heightCm: 165, age: 30, sex: .female), 1320.25, 0.01), "Mifflin kadın")
    check(near(EnergyMath.netKcal(met: 4, weightKg: 80, minutes: 60), 240), "net MET: (4-1)*80*1 = 240")
    check(EnergyMath.netKcal(met: 0.9, weightKg: 80, minutes: 60) == 0, "MET<1 negatif olmaz")
    let s10k = EnergyMath.stepNetKcal(steps: 10000, heightCm: 177, weightKg: 80)
    check(s10k > 270 && s10k < 320, "10.000 adım net ≈ 294 kcal (\(Int(s10k)))")
    check(EnergyMath.stepsFromWalking(minutes: 20, intensity: .moderate) == 2100, "20 dk orta yürüyüş = 2100 adım")
    check(p.goal == .recomp && p.occupation == .desk && p.heightCm == 177 && p.waistCm == 93, "başlangıç profili")

    // --- Eksik Health verisi sıfır sayılmaz
    let none = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete))
    check(none.method == .profile, "Health yok → profil yöntemi")
    check(none.totalSteps == nil, "adım bilinmiyor → nil (0 değil)")
    check(near(none.movement.kcal, bmr * 0.10, 1), "sedanter hareket = BMR × 0.10")
    check(near(none.tdee, (bmr * 1.1) * 1.1, 1), "TDEE = (BMR+hareket) × 1.1 TEF")
    check(none.notes.contains { $0.contains("sıfır kabul edilmedi") }, "eksik veri notu")

    // Aktif enerji 0 ama 8000 adım: Health enerjisi yetersiz → adım yöntemi
    let zeroActive = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 8000, hkActiveKcal: 0))
    check(zeroActive.method == .steps, "aktif enerji 0 + adım var → adım yöntemi")
    check(zeroActive.movement.kcal > 200, "adım enerjisi sayıldı")

    // --- Health yöntemi: adımlar aktif enerjiye dahil, tekrar eklenmez
    let h = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 9000, hkActiveKcal: 420, hkRestingKcal: 1750))
    check(h.method == .health, "Health yöntemi")
    check(h.ree.source == .device && near(h.ree.kcal, 1750) && h.resting.used == .healthDay, "Health dinlenme enerjisi (Apple Health tahmini) kullanıldı")
    check(near(h.movement.kcal, 420), "hareket = aktif enerji; adım enerjisi eklenmedi (\(h.movement.kcal))")
    check(near(h.tdee, (1750 + 420) * 1.1, 1), "Health TDEE")
    // Mantıksız dinlenme enerjisi → BMR
    let weird = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 9000, hkActiveKcal: 420, hkRestingKcal: 600))
    check(weird.ree.source == .estimated && near(weird.ree.kcal, bmr), "makul olmayan dinlenme enerjisi → BMR")

    // --- Mükerrer: Health'te kayıtlı voleybol + manuel voleybol
    let hkVolley = HKWorkoutInfo(id: "w1", kind: .volleyball, name: "Voleybol (Watch)", start: at(19), end: at(20, 30), activeKcal: 350)
    let manualVolley = ActivityInput(id: "m1", kind: .volleyball, intensity: .moderate, minutes: 90, start: at(19, 10))
    let dup = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 12000, hkActiveKcal: 900,
                                                  hkWorkouts: [hkVolley], activities: [manualVolley]))
    check(dup.method == .health, "dup: Health yöntemi")
    check(dup.activities.first { $0.id == "m1" }?.status == .excluded, "manuel voleybol Health ile eşleşti → hariç")
    check(dup.activities.first { $0.id == "hk-w1" }?.status == .counted && dup.activities.first { $0.id == "hk-w1" }?.source == .device, "Health antrenmanı Apple Health tahmini, bir kez sayıldı")
    check(near(dup.movement.kcal, 550), "hareket = aktif 900 − antrenman 350")
    check(near(dup.movement.kcal + dup.exerciseKcal + dup.activities.filter { $0.status == .includedInHealth }.reduce(0) { $0 + $1.kcal }, 900, 1),
          "toplam aktif = Health aktif enerjisi (900), mükerrer yok")
    check(near(dup.tdee, (bmr + 900) * 1.1, 1), "dup TDEE yalnızca bir kez sayar")

    // Saatsiz manuel kayıt: aynı tür + benzer süre → eşleşir; farklı tür → eşleşmez
    let noTime = ActivityInput(id: "m2", kind: .volleyball, minutes: 80)
    check(ActivityMatcher.match([noTime], [hkVolley]) == ["m2": "w1"], "saatsiz eşleşme (aynı tür, benzer süre)")
    let otherKind = ActivityInput(id: "m3", kind: .football, minutes: 90)
    check(ActivityMatcher.match([otherKind], [hkVolley]).isEmpty, "saatsiz farklı tür eşleşmez")
    // Bir Health antrenmanı yalnızca bir kez eşleşir
    let two = ActivityMatcher.match([manualVolley, noTime], [hkVolley])
    check(two.count == 1 && two["m1"] == "w1", "tek Health antrenmanı → tek eşleşme")
    // Çakışmayan saatler eşleşmez
    let morning = ActivityInput(id: "m4", kind: .volleyball, minutes: 60, start: at(8))
    check(ActivityMatcher.match([morning], [hkVolley]).isEmpty, "çakışmayan saat eşleşmez")

    // --- Cihaz üzerindeyken yapılan aktivite Health yönteminde tekrar eklenmez
    let worn = ActivityInput(id: "m5", kind: .football, minutes: 60, deviceWorn: true)
    let wornRes = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 10000, hkActiveKcal: 700, activities: [worn]))
    check(wornRes.activities.first?.status == .includedInHealth, "cihaz üzerindeydi → aktif enerjiye dahil")
    check(near(wornRes.tdee, (bmr + 700) * 1.1, 1), "cihazlı aktivite TDEE'ye ikinci kez eklenmedi")
    // Telefonsuz voleybol Health yönteminde net MET ile eklenir
    let unworn = ActivityInput(id: "m6", kind: .volleyball, intensity: .moderate, minutes: 60)
    let unwornRes = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 6000, hkActiveKcal: 300, activities: [unworn]))
    check(near(unwornRes.exerciseKcal, 240), "telefonsuz voleybol net 240 kcal eklendi (\(unwornRes.exerciseKcal))")
    check(unwornRes.activities.first?.source == .estimated, "manuel aktivite tahmini etiketli")

    // --- Manuel adımlar: Health 6200 + manuel 1500 = 7700
    let ms = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 6200, hkActiveKcal: 280, manualSteps: 1500))
    check(ms.totalSteps == 7700, "toplam adım 7700 (\(String(describing: ms.totalSteps)))")
    let msEnergy = EnergyMath.stepNetKcal(steps: 1500, heightCm: 177, weightKg: 80)
    check(near(ms.movement.kcal, 280 + msEnergy, 0.5), "manuel adım enerjisi Health aktifine eklendi")
    check(ms.movement.source == .estimated, "manuel adım içeren hareket tahmini")
    // Manuel adım + telefonsuz voleybol: voleybolun ima ettiği adımlar düşülür
    let volley60 = ActivityInput(id: "m7", kind: .volleyball, minutes: 60)   // 25 adım/dk → 1500
    let overlap = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 6200, hkActiveKcal: 280,
                                                      manualSteps: 2000, activities: [volley60]))
    check(overlap.countedManualSteps == 2000 && overlap.totalSteps == 8200, "manuel adımlar spora kendiliğinden sayılmaz (\(overlap.countedManualSteps))")
    check(near(overlap.movement.kcal, 280 + EnergyMath.stepNetKcal(steps: 2000, heightCm: 177, weightKg: 80), 0.5), "2000 manuel adımın tamamı günlük harekette")

    // Adım yöntemi: saatli koşu adımları Health adımlarından düşülür, koşu net MET ile eklenir
    let run = ActivityInput(id: "m8", kind: .running, intensity: .moderate, minutes: 30, deviceWorn: true)
    let st = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 10000, activities: [run]))
    check(st.method == .steps, "adım yöntemi")
    let stepsAfter = 10000.0 - 160 * 30
    let living = bmr * 0.10 * (1 - 30.0 / 960)
    check(near(st.movement.kcal, living + EnergyMath.stepNetKcal(steps: stepsAfter, heightCm: 177, weightKg: 80), 1),
          "koşu adımları hareketten çıkarıldı (\(st.movement.kcal))")
    check(near(st.exerciseKcal, EnergyMath.netKcal(met: 9, weightKg: 80, minutes: 30), 0.5), "koşu net MET")

    // --- Geçmiş tarihli aktivite: tam gün, planlananlar sayılmaz
    let pastPlanned = ActivityInput(id: "pl1", kind: .football, minutes: 60, isPlanned: true)
    let pastDone = ActivityInput(id: "pd1", kind: .volleyball, minutes: 90)
    let past = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, activities: [pastPlanned, pastDone]))
    check(past.activities.first { $0.id == "pl1" }?.status == .excluded, "geçmiş gün: yapılmamış plan sayılmaz")
    check(near(past.exerciseKcal, EnergyMath.netKcal(met: 4, weightKg: 80, minutes: 90)), "geçmiş tarihli voleybol sayıldı")
    check(!past.isProjection, "geçmiş gün öngörü değil")

    // --- Bugün (tamamlanmamış): geçmiş ortalama ve plan
    // 09:36: uyanık saatlerin %16'sı geçti
    let todayIn = DayEnergyInput(profile: p, phase: .inProgress(elapsedFraction: 0.4), hkSteps: 2500, hkActiveKcal: 160,
                                 activities: [ActivityInput(id: "pl2", kind: .volleyball, minutes: 90, isPlanned: true)],
                                 typicalMovement: 380, typicalMovementDays: 10)
    let today = EnergyCalculator.day(todayIn)
    let remaining = 1 - EnergyCalculator.wakingShareElapsed(0.4)
    check(near(remaining, 0.8375, 0.001), "kalan uyanık saat payı")
    check(today.isProjection, "bugün öngörü")
    check(near(today.projectedMovement, 160 + 380 * remaining), "öngörü = şimdiye kadar + beklenen × kalan pay (\(today.projectedMovement))")
    check(today.projectedMovement > today.movement.kcal, "yalnızca o ana kadarki 160 kcal kullanılmadı")
    check(today.activities.first?.status == .planned, "plan öngörüye eklendi")
    check(near(today.tdee, (bmr + 160 + 380 * remaining + 360) * 1.1, 1), "bugün öngörülen TDEE (\(today.tdee))")
    check(near(today.activeSoFar, 160), "şimdiye kadar aktif = 160")
    // Akşam: hareketin çoğu gerçekleşmiş, ortalamayla sınırlanmaz
    var evening = todayIn; evening.phase = .inProgress(elapsedFraction: 22.0 / 24); evening.hkActiveKcal = 520; evening.activities = []
    check(near(EnergyCalculator.day(evening).projectedMovement, 520 + 380 * (1 - EnergyCalculator.wakingShareElapsed(22.0 / 24))),
          "akşam: gerçekleşen + kalan 1 saatin payı")
    // Plan gerçekleşti (aynı tür) → tekrar sayılmaz
    var doneToo = todayIn
    doneToo.activities.append(ActivityInput(id: "d2", kind: .volleyball, minutes: 90))
    let dt = EnergyCalculator.day(doneToo)
    check(dt.activities.first { $0.id == "pl2" }?.status == .excluded, "gerçekleşen plan tekrar sayılmaz")
    check(near(dt.exerciseKcal, 360), "yalnızca gerçekleşen voleybol (\(dt.exerciseKcal))")
    // Geçmiş yokken bugün: profil seviyesiyle öngörü, eksik veri 0 sayılmaz
    var noHist = todayIn; noHist.typicalMovement = nil; noHist.activities = []
    check(near(EnergyCalculator.day(noHist).projectedMovement, max(bmr * 0.10, 160 + bmr * 0.10 * remaining), 1), "geçmiş yok → profil seviyesiyle öngörü")

    // --- Kuvvet antrenmanı: hacimden bağımsız
    let light = StrengthWorkoutInput(totalSeconds: 3600, setSeconds: 900, measuredSetCount: 18, restSeconds: 2400, completedSets: 18, averageRIR: 2)
    let e1 = StrengthEstimator.estimate(light, weightKg: 80)
    check(e1.usedMeasuredTiming && e1.intensity == .moderate, "ölçülen süreler + RIR 2 → orta")
    check(e1.netKcal > 150 && e1.netKcal < 350, "60 dk kuvvet ≈ 150-350 kcal (\(Int(e1.netKcal)))")
    check(StrengthEstimator.estimate(light, weightKg: 80) == e1, "aynı süre/yoğunluk → aynı sonuç (hacim girdisi yok)")
    let unmeasured = StrengthEstimator.estimate(StrengthWorkoutInput(totalSeconds: 3600, completedSets: 18), weightKg: 80)
    check(!unmeasured.usedMeasuredTiming && unmeasured.intensity == .moderate, "ölçüm yok → toplam süre, set yoğunluğu orta")
    check(near(unmeasured.netKcal, 3.5 * 80, 1), "ölçümsüz 60 dk orta = net 280")
    let paused = StrengthEstimator.estimate(StrengthWorkoutInput(totalSeconds: 7200, pauseSeconds: 3600, completedSets: 18), weightKg: 80)
    check(paused.minutes == 60, "uzun duraklama süreden çıkarıldı")
    let huge = StrengthEstimator.estimate(StrengthWorkoutInput(totalSeconds: 6 * 3600, completedSets: 20), weightKg: 80)
    check(huge.minutes == 180, "süre 180 dk ile sınırlı")
    // Kuvvet kaydı elle düzeltildiyse düzeltme kullanılır
    let ov = ActivityInput(id: "s1", kind: .strength, minutes: 60, kcalOverride: 150, precomputedKcal: 280)
    check(ov.estimatedNetKcal(weightKg: 80) == 150, "elle düzeltme tahmini ezer")

    // --- Kalori hedefi
    let t = CalorieTargets.target(tdee: 2500, bmr: bmr, sex: .male, goal: .recomp)
    check(t.goalDeficit == 250 && t.recommended == 2250, "rekomp: %10 açık (\(t.recommended))")
    let fl = CalorieTargets.target(tdee: 2500, bmr: bmr, sex: .male, goal: .fatLoss)
    check(fl.goalDeficit == 500 && fl.recommended == 2000, "yağ kaybı: en fazla 500")
    let gain = CalorieTargets.target(tdee: 2500, bmr: bmr, sex: .male, goal: .gain)
    check(gain.recommended == 2750 && gain.totalDeficit == -250, "kas kazanımı: fazla")
    let buf = CalorieTargets.target(tdee: 2800, bmr: bmr, sex: .male, goal: .maintain, estimatedExerciseKcal: 600)
    check(buf.estimateBuffer == 150 && buf.recommended == 2650, "tahmini spor kalorisinin %25'i hedefe eklenmez")
    let capBuf = CalorieTargets.target(tdee: 3500, bmr: bmr, sex: .male, goal: .maintain, estimatedExerciseKcal: 2000)
    check(capBuf.estimateBuffer == 200, "güvenlik payı en fazla 200")
    let floorT = CalorieTargets.target(tdee: 1900, bmr: bmr, sex: .male, goal: .fatLoss)
    check(Double(floorT.recommended) >= bmr && floorT.floorApplied, "alt sınır BMR (\(floorT.recommended))")
    let capT = CalorieTargets.target(tdee: 2000, bmr: 1200, sex: .female, goal: .fatLoss, estimatedExerciseKcal: 800, adjustment: -200)
    check(capT.capApplied && capT.recommended == 1500, "toplam açık %25'i aşmaz (\(capT.recommended))")
    let adj = CalorieTargets.target(tdee: 2500, bmr: bmr, sex: .male, goal: .recomp, adjustment: 100)
    check(adj.recommended == 2350, "onaylı düzeltme uygulanır")

    // --- Eğilim
    let now = day
    func dv(_ daysAgo: Int, _ v: Double) -> DatedValue { DatedValue(date: now.addingTimeInterval(-Double(daysAgo) * 86400), value: v) }
    let few = AdaptiveEnergy.assess(goal: .recomp, weights: [dv(10, 80), dv(3, 79.5)], waists: [], performance: [],
                                    now: now, lastAdjustmentAt: nil, currentAdjustment: 0)
    check(few.status == .insufficientData && few.suggestedDelta == 0 && !few.canApply, "yetersiz veri → değişiklik yok")
    // Hızlı kayıp (haftada ~1,2 kg)
    let fast = AdaptiveEnergy.assess(goal: .recomp, weights: [dv(21, 82), dv(14, 80.8), dv(7, 79.6), dv(0, 78.4)], waists: [],
                                     performance: [], now: now, lastAdjustmentAt: nil, currentAdjustment: 0)
    check(fast.status == .tooFast && fast.suggestedDelta == 100 && fast.canApply, "rekomp hızlı kayıp → +100")
    check(near(fast.weeklyRateKg ?? 0, -1.2, 0.01), "regresyon eğimi -1.2 kg/hafta")
    // Kilo sabit, bel azalıyor → rekomp yolunda
    let stable = AdaptiveEnergy.assess(goal: .recomp, weights: [dv(21, 80), dv(14, 80.1), dv(7, 79.9), dv(0, 80)],
                                       waists: [dv(21, 93), dv(0, 91.5)], performance: [], now: now, lastAdjustmentAt: nil, currentAdjustment: 0)
    check(stable.status == .onTrack && stable.suggestedDelta == 0, "kilo sabit, bel azalıyor → değişiklik yok")
    // Kilo artıyor, bel artıyor (rekomp) → azalt
    let up = AdaptiveEnergy.assess(goal: .recomp, weights: [dv(21, 80), dv(14, 80.4), dv(7, 80.8), dv(0, 81.2)],
                                   waists: [dv(21, 93), dv(0, 94.2)], performance: [], now: now, lastAdjustmentAt: nil, currentAdjustment: 0)
    check(up.status == .tooSlow && up.suggestedDelta == -100, "kilo+bel artıyor → -100")
    // Son düzeltmeden 14 gün geçmedi → uygulanamaz
    let recent = AdaptiveEnergy.assess(goal: .recomp, weights: [dv(21, 82), dv(14, 80.8), dv(7, 79.6), dv(0, 78.4)], waists: [],
                                       performance: [], now: now, lastAdjustmentAt: now.addingTimeInterval(-5 * 86400), currentAdjustment: 100)
    check(recent.suggestedDelta == 100 && !recent.canApply, "14 gün kuralı")
    // Performans düşüşü (açıkta) → açığı azalt
    let perf = [PerformancePoint(date: now.addingTimeInterval(-25 * 86400), exerciseId: "a", estimatedOneRepMax: 100),
                PerformancePoint(date: now.addingTimeInterval(-3 * 86400), exerciseId: "a", estimatedOneRepMax: 94),
                PerformancePoint(date: now.addingTimeInterval(-24 * 86400), exerciseId: "b", estimatedOneRepMax: 60),
                PerformancePoint(date: now.addingTimeInterval(-2 * 86400), exerciseId: "b", estimatedOneRepMax: 57)]
    check(near(AdaptiveEnergy.performanceChange(perf, from: now.addingTimeInterval(-28 * 86400), to: now) ?? 0, -5.5, 0.01), "performans değişimi -5.5%")
    let perfDown = AdaptiveEnergy.assess(goal: .fatLoss, weights: [dv(21, 80), dv(14, 79.7), dv(7, 79.4), dv(0, 79.1)], waists: [],
                                         performance: perf, now: now, lastAdjustmentAt: nil, currentAdjustment: 0)
    check(perfDown.status == .tooFast && perfDown.suggestedDelta == 100, "açıkta performans düşüşü → +100")
    // Toplam düzeltme sınırı
    let maxed = AdaptiveEnergy.assess(goal: .recomp, weights: [dv(21, 82), dv(14, 80.8), dv(7, 79.6), dv(0, 78.4)], waists: [],
                                      performance: [], now: now, lastAdjustmentAt: nil, currentAdjustment: 450)
    check(maxed.suggestedDelta == 0, "±500 sınırı")

    // --- Yedek v3: v2 dosyası okunur, yeni alanlar opsiyonel
    let v2 = #"{"format":"sportakip-backup","formatVersion":2,"exportedAt":"2026-01-01T10:00:00Z","exercises":[],"programs":[],"sessions":[],"measurements":[]}"#
    let dec = try? BackupFile.decode(Data(v2.utf8))
    check(dec != nil && dec?.profile == nil && dec?.activities == nil, "v2 yedek v3 uygulamada okunur")
    var file = BackupFile(exportedAt: day, exercises: [], programs: [], sessions: [], measurements: [],
                          profile: .init(age: 30, sex: "male", heightCm: 177, weightKg: 80, waistCm: 93, activityLevel: "sedentary",
                                         occupation: "desk", goal: "recomp", trainingDaysText: "2-3", calorieAdjustment: 100,
                                         adjustmentUpdatedAt: day, healthKitEnabled: true, favoriteKinds: ["volleyball"]),
                          manualSteps: [.init(uid: UUID(), date: day, steps: 1500, source: "quick", minutes: nil, note: "")],
                          activities: [.init(uid: UUID(), date: day, startTime: at(19), minutes: 90, kind: "volleyball", intensity: "moderate",
                                             kcalOverride: nil, deviceWorn: false, isPlanned: false, note: "", source: "manual",
                                             sessionUID: nil, estimatedKcal: 360, estimateNote: "")])
    file.formatVersion = BackupFile.currentFormatVersion
    let data = try! BackupFile.encoder().encode(file)
    let back = try? BackupFile.decode(data)
    check(back?.profile == file.profile && back?.manualSteps == file.manualSteps && back?.activities == file.activities, "v3 yedek gidiş-dönüş")
    check(BackupFile.currentFormatVersion == 3, "format v3")
}

func runIllustrationTests() {
    func sym(_ id: String, _ m: String = "") -> String { ExerciseIllustration.style(exerciseId: id, muscleGroup: m).symbol }
    check(sym("leg_press", "Quadriceps") == "figure.strengthtraining.functional", "leg press → bacak figürü")
    check(sym("machine_chest_press", "Chest") == "figure.strengthtraining.traditional", "chest press")
    check(sym("lat_pulldown", "Back") == "figure.rower", "pulldown → çekiş")
    check(sym("cable_crunch", "Core") == "figure.core.training", "crunch 'run' ile karışmaz")
    check(sym("narrow_grip_bench_press", "Chest") == "figure.strengthtraining.traditional", "narrow 'row' ile karışmaz")
    check(sym("leg_curl", "Hamstrings") == "figure.strengthtraining.functional", "leg curl bacak")
    check(sym("dumbbell_bicep_curl", "Biceps") == "dumbbell.fill", "biceps curl")
    check(sym("plank", "Core") == "figure.core.training", "plank")
    check(sym("kedi_deve") == "figure.flexibility", "esneme")
    check(sym("bilinmeyen_hareket", "Glutes") == "figure.strengthtraining.functional", "kas grubundan yedek")
    check(ExerciseIllustration.tint(muscleGroup: "Chest") == .red && ExerciseIllustration.tint(muscleGroup: "") == .indigo, "renk")
}

func runWeeklyReportTests() {
    let cal = CalendarHelper.calendar
    let monday = cal.date(from: DateComponents(year: 2026, month: 12, day: 7))!
    func day(_ i: Int, tdee: Double, training: Bool, complete: Bool = true, steps: Double? = 7000, method: EnergyMethod = .health) -> ReportDay {
        ReportDay(date: cal.date(byAdding: .day, value: i, to: monday)!, isComplete: complete, tdee: tdee, ree: 1760,
                  movement: tdee - 1760 - (training ? 300 : 0) - tdee * 0.09, exercise: training ? 300 : 0,
                  estimatedExercise: training ? 300 : 0, tef: tdee * 0.09, target: Int(tdee) - 300, steps: steps, method: method,
                  isTrainingDay: training, minutesByKind: training ? [.volleyball: 90] : [:])
    }
    let p = ProfileData.initial
    let bmr = EnergyMath.bmr(weightKg: 80, heightCm: 177, age: 30, sex: .male)
    let week = [day(0, tdee: 2700, training: true), day(1, tdee: 2300, training: false), day(2, tdee: 2750, training: true),
                day(3, tdee: 2350, training: false), day(4, tdee: 2300, training: false, steps: nil, method: .profile),
                day(5, tdee: 2800, training: true), day(6, tdee: 2400, training: false)]
    let prev = (0..<7).map { ReportDay(date: cal.date(byAdding: .day, value: $0 - 7, to: monday)!, isComplete: true, tdee: 2300, ree: 1760,
                                       movement: 330, exercise: 0, tef: 210, target: 2070, steps: 5000, method: .health, isTrainingDay: false) }
    let r = WeeklyReportBuilder.build(weekStart: monday, weekEnd: cal.date(byAdding: .day, value: 6, to: monday)!, days: week, previous: prev,
                                      profile: p, bmr: bmr, adjustment: 0, weightChange: -0.3, waistChange: -0.5)
    let avg = week.map(\.tdee).reduce(0, +) / 7
    check(r.analyzedDays == 7 && r.isWeekComplete, "7 tam gün")
    check(abs((r.averageTDEE ?? 0) - avg) < 0.01, "ortalama harcama")
    check(r.trainingDays == 3 && r.restDays == 4, "antrenman/dinlenme günleri")
    check(abs((r.averageTrainingDayTDEE ?? 0) - 2750) < 0.01 && abs((r.averageRestDayTDEE ?? 0) - 2337.5) < 0.01, "gün tipine göre ortalama")
    check(r.highest?.tdee == 2800 && r.lowest?.tdee == 2300, "en yüksek/düşük")
    check(r.stepDays == 6, "adım verisi olmayan gün ortalamaya girmez (sıfır sayılmaz)")
    check(r.minutesByKind.first?.kind == .volleyball && r.totalActivityMinutes == 270, "aktivite süreleri")
    check(r.healthDays == 6 && r.findings.contains { $0.contains("Apple Health enerji verisi olmadan") }, "tahmin edilen gün notu")
    check(r.findings.contains { $0.contains("arttı") }, "önceki haftaya göre artış")
    let expected = CalorieTargets.target(tdee: avg, bmr: bmr, sex: .male, goal: .recomp, estimatedExerciseKcal: 900.0 / 7).recommended
    check(r.nextWeekTarget?.recommended == expected, "gelecek hafta önerisi = ortalama harcamadan hedef (\(String(describing: r.nextWeekTarget?.recommended)))")
    check((r.nextWeekTrainingDayTarget ?? 0) > (r.nextWeekRestDayTarget ?? 0), "antrenman günü önerisi dinlenme gününden yüksek")
    // Devam eden hafta: yalnızca tamamlanan günler; az veri → önceki haftayla harmanlanır
    let partial = [day(0, tdee: 2700, training: true), day(1, tdee: 2300, training: false), day(2, tdee: 2000, training: false, complete: false)]
    let pr = WeeklyReportBuilder.build(weekStart: monday, weekEnd: cal.date(byAdding: .day, value: 6, to: monday)!, days: partial, previous: prev,
                                       profile: p, bmr: bmr, adjustment: 0, weightChange: nil, waistChange: nil)
    check(pr.analyzedDays == 2 && !pr.isWeekComplete, "bugün analize girmez")
    check(pr.findings.contains { $0.contains("önceki haftayla birlikte 9 güne") }, "az veri → harmanlama")
    let blended = (2700.0 + 2300 + 2300 * 7) / 9
    check(abs((pr.nextWeekTarget?.tdee ?? 0) - blended) < 0.01, "harmanlanmış temel")
    let empty = WeeklyReportBuilder.build(weekStart: monday, weekEnd: monday, days: [], previous: [], profile: p, bmr: bmr,
                                          adjustment: 0, weightChange: nil, waistChange: nil)
    check(empty.averageTDEE == nil && empty.nextWeekTarget == nil, "veri yok → öneri yok")
    let text = WeeklyReportBuilder.text(r, goal: .recomp, dayFormatter: { _ in "g" })
    check(text.contains("Gelecek hafta önerilen günlük alım") && text.contains("tahminidir"), "rapor metni")
}

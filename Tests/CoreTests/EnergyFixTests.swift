import Foundation

/// Enerji algoritması düzeltmeleri: eksik HealthKit verisi, manuel adımlar, mükerrer aktivite kalorileri, hedef sınırları.
func runEnergyFixTests() {
    let p = ProfileData.initial
    let cal = CalendarHelper.calendar
    let day = cal.date(from: DateComponents(year: 2026, month: 6, day: 10))!
    func at(_ h: Int, _ m: Int = 0) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: day)! }
    func near(_ a: Double, _ b: Double, _ tol: Double = 0.5) -> Bool { abs(a - b) <= tol }
    let bmr = EnergyMath.bmr(weightKg: 80, heightCm: 177, age: 30, sex: .male)
    let step = { (n: Double) in EnergyMath.stepNetKcal(steps: n, heightCm: 177, weightKg: 80) }

    // MARK: 1) Dinlenme ortalaması yalnızca tam ve yeterli veri içeren günlerden
    let samples = [
        RestingSample(kcal: 1800, bmr: bmr, isComplete: true, dataComplete: true),
        RestingSample(kcal: 1820, bmr: bmr, isComplete: true, dataComplete: true),
        RestingSample(kcal: 1790, bmr: bmr, isComplete: true, dataComplete: true),
        RestingSample(kcal: 900, bmr: bmr, isComplete: true, dataComplete: false),   // gün ortasında okunmuş
        RestingSample(kcal: 700, bmr: bmr, isComplete: false, dataComplete: false),  // devam eden gün
        RestingSample(kcal: nil, bmr: bmr, isComplete: true, dataComplete: true),    // veri yok
        RestingSample(kcal: 1000, bmr: bmr, isComplete: true, dataComplete: true),   // saat takılmamış (makul değil)
    ]
    let ref = RestingEnergy.reference(samples)
    check(ref?.days == 3 && near(ref?.kcal ?? 0, 1803.33, 0.01), "dinlenme ortalaması yalnızca 3 tam/yeterli gün (\(String(describing: ref)))")
    check(RestingEnergy.reference(Array(samples.prefix(2))) == nil, "3'ten az yeterli gün → ortalama yok")
    check(RestingEnergy.reference(samples.suffix(4).map { $0 }) == nil, "eksik/devam eden/boş günlerden ortalama çıkmaz")

    // MARK: 2) Formül ayrıca hesaplanır, eksikse formül, belirgin fark gösterilir
    let noRest = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 9000, hkActiveKcal: 420))
    check(noRest.resting.used == .formula && near(noRest.ree.kcal, bmr) && noRest.resting.healthKcal == nil, "Health dinlenme yok → formül")
    check(noRest.resting.reason.contains("sıfır kabul edilmedi") && noRest.ree.source == .estimated, "eksik dinlenme sıfır sayılmaz")
    let high = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 9000, hkActiveKcal: 420, hkRestingKcal: 2000))
    check(high.resting.used == .healthDay && near(high.resting.formulaKcal, bmr), "makul Health değeri kullanılır, formül yine hesaplanır")
    check(high.resting.isSignificant && near(high.resting.differencePct ?? 0, (2000 / bmr - 1) * 100, 0.01), "belirgin fark (%13,6)")
    check(high.notes.contains { $0.contains("formülden") && $0.contains("yüksek") }, "fark kullanıcıya not olarak gösterilir")
    let close = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 9000, hkActiveKcal: 420, hkRestingKcal: 1800))
    check(!close.resting.isSignificant && !close.notes.contains { $0.contains("formülden") }, "küçük fark notu yok")
    // Gün ortasında okunmuş (eksik) geçmiş gün: dinlenme formül/ortalama, hareket öngörülür
    let partial = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 3000, hkActiveKcal: 150, hkRestingKcal: 900,
                                                      hkDataComplete: false, typicalMovement: 400, typicalMovementDays: 7))
    check(!partial.healthDataComplete && partial.isProjection, "eksik Health günü işaretlendi")
    check(partial.resting.used == .formula && near(partial.ree.kcal, bmr), "eksik günün 900 kcal dinlenme değeri kullanılmadı")
    check(near(partial.projectedMovement, 400), "eksik günün hareketi ortalamayla tamamlandı (\(partial.projectedMovement))")
    var partialRef = DayEnergyInput(profile: p, phase: .complete, hkSteps: 3000, hkActiveKcal: 150, hkRestingKcal: 900, hkDataComplete: false)
    partialRef.restingReference = 1800; partialRef.restingReferenceDays = 5
    check(EnergyCalculator.day(partialRef).resting.used == .healthAverage, "eksik gün → tam günlerin ortalaması")
    // Bugün: bugünün kısmi değeri değil, ortalama kullanılır
    let todayRest = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .inProgress(elapsedFraction: 0.5), hkSteps: 4000, hkActiveKcal: 200,
                                                        hkRestingKcal: 880, restingReference: 1790, restingReferenceDays: 6))
    check(todayRest.resting.used == .healthAverage && near(todayRest.ree.kcal, 1790) && todayRest.resting.healthDays == 6, "bugün: ortalama, devam eden gün değil")

    // MARK: 3) Apple Health değerleri "ölçülen" diye etiketlenmez
    check(EnergySource.device.title == "Apple Health tahmini" && EnergySource.device.rawValue == "health_estimate", "Health etiketi tahmini")
    check(!high.notes.joined().contains("ölçülen"), "notlarda 'ölçülen' yok")
    check(EnergyMethod.health.title.contains("tahmini"), "yöntem adı tahmini")

    // MARK: 4–5) Manuel adımlar: sınıf kullanıcıda, toplam doğru
    let volley = ActivityInput(id: "v", kind: .volleyball, minutes: 60)
    let mv = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 6000, hkActiveKcal: 300,
                                                 stepEntries: [ManualStepInput(id: "a", steps: 2000)], activities: [volley]))
    check(mv.steps.manualMovement == 2000 && mv.totalSteps == 8000, "günlük hareketlilik adımları spora sayılmadı, toplam 8000")
    check(near(mv.movement.kcal, 300 + step(2000)), "adım enerjisi günlük harekette")
    let ex = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 6000, hkActiveKcal: 300,
                                                 stepEntries: [ManualStepInput(id: "b", steps: 1500, category: .exercise)], activities: [volley]))
    check(ex.steps.manualExercise == 1500 && ex.totalSteps == 7500, "spor adımları toplama eklendi")
    check(ex.stepComponents.first?.status == .insideActivity && near(ex.movement.kcal, 300), "spor adımı enerjisi spora dahil, harekete eklenmedi")
    check(near(ex.exerciseKcal, EnergyMath.netKcal(met: 4, weightKg: 80, minutes: 60)), "voleybol bir kez")
    let exAlone = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 6000, hkActiveKcal: 300,
                                                      stepEntries: [ManualStepInput(id: "c", steps: 1500, category: .exercise)]))
    check(near(exAlone.exerciseKcal, step(1500)) && exAlone.stepComponents.first?.status == .counted, "spor kaydı yoksa spor adımı tahmini eklenir")
    let mixed = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 5000, hkActiveKcal: 250,
                                                    stepEntries: [ManualStepInput(id: "d", steps: 1000), ManualStepInput(id: "e", steps: 700, category: .exercise)],
                                                    activities: [volley]))
    check(mixed.totalSteps == 6700 && mixed.countedManualSteps == 1700, "toplam = Health + iki sınıf manuel (6700)")
    let onlyManual = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, manualSteps: 1500))
    check(onlyManual.method == .profile && onlyManual.totalSteps == 1500, "Health adımı yokken manuel adım toplamda (nil değil)")
    let nothing = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete))
    check(nothing.totalSteps == nil && nothing.steps.health == nil, "hiç adım yok → bilinmiyor (0 değil)")

    // MARK: 6) Zaman aralıklarıyla mükerrer önleme
    // a) Saatli manuel yürüyüş adımı, Apple Health yürüyüş antrenmanıyla aynı saatte → cihaz kaydetmiş
    let hkWalk = HKWorkoutInfo(id: "hw", kind: .walking, name: "Yürüyüş", start: at(8), end: at(8, 30), activeKcal: 90)
    let walkDup = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 7000, hkActiveKcal: 400, hkWorkouts: [hkWalk],
                                                      stepEntries: [ManualStepInput(id: "w", steps: 3150, start: at(8), minutes: 30)]))
    check(walkDup.steps.manualExcluded == 3150 && walkDup.totalSteps == 7000, "aynı saatteki manuel adımlar toplama ikinci kez girmez")
    check(near(walkDup.movement.kcal, 400 - 90), "çakışan manuel adım enerjisi eklenmez")
    // b) Saatli manuel adım, telefonsuz kuvvet antrenmanıyla çakışıyor → adım toplamda, enerji antrenmanda
    let strength = ActivityInput(id: "s", kind: .strength, minutes: 60, start: at(18), precomputedKcal: 280)
    let stepInGym = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 6000, hkActiveKcal: 300,
                                                        stepEntries: [ManualStepInput(id: "g", steps: 1200, start: at(18, 30), minutes: 30)],
                                                        activities: [strength]))
    check(stepInGym.totalSteps == 7200 && near(stepInGym.movement.kcal, 300), "antrenman içindeki adımların enerjisi tekrar eklenmedi")
    // c) Saatlik aktif enerji: antrenman saatinde Health'in kaydettiği enerji düşülür
    var hourly = Array(repeating: 10.0, count: 24); hourly[18] = 120
    let hrIn = DayEnergyInput(profile: p, phase: .complete, hkSteps: 9000, hkActiveKcal: 600, hkActiveHourly: hourly, activities: [strength])
    let hr = EnergyCalculator.day(hrIn)
    let sc = hr.activities.first { $0.id == "s" }
    check(sc?.status == .counted && near(sc?.kcal ?? 0, 160), "kuvvet 280 − aynı saatte Health 120 = 160 (\(sc?.kcal ?? 0))")
    check(near(hr.tdee, (bmr + 600 + 160) * 1.1, 1), "aktif enerji + yalnızca fark")
    hourly[18] = 400
    let covered = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 9000, hkActiveKcal: 900, hkActiveHourly: hourly, activities: [strength]))
    check(covered.activities.first?.status == .includedInHealth && near(covered.exerciseKcal, 0), "Health saatlik enerjisi tahmini kapsıyor → eklenmez")
    // d) Saatlik veri yoksa: cihaz üzerindeydi bayrağı kullanılır
    let worn = ActivityInput(id: "s2", kind: .strength, minutes: 60, start: at(18), precomputedKcal: 280, deviceWorn: true)
    check(EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 9000, hkActiveKcal: 700, activities: [worn]))
            .activities.first?.status == .includedInHealth, "saatlik veri yok + cihaz üzerindeydi → aktif enerjiye dahil")
    // e) Manuel yürüyüş ile ağırlık antrenmanı saatleri çakışıyor → ortak 30 dk bir kez
    let walk = ActivityInput(id: "wk", kind: .walking, intensity: .moderate, minutes: 45, start: at(18, 30))
    let both = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 6000, hkActiveKcal: 300, activities: [strength, walk]))
    let walkFull = EnergyMath.netKcal(met: 3.5, weightKg: 80, minutes: 45)
    check(near(both.activities.first { $0.id == "s" }?.kcal ?? 0, 280), "yoğun olan (kuvvet) tam sayıldı")
    check(near(both.activities.first { $0.id == "wk" }?.kcal ?? 0, walkFull * 15 / 45), "yürüyüşün yalnızca çakışmayan 15 dk'sı (\(both.activities.first { $0.id == "wk" }?.kcal ?? 0))")
    check(both.activities.first { $0.id == "wk" }?.detail?.contains("çakıştı") == true, "çakışma açıklaması")
    // f) Apple Health yürüyüşü + manuel yürüyüş aynı saatte → manuel eşleşir, bir kez
    let mWalk = ActivityInput(id: "mw", kind: .walking, minutes: 30, start: at(8, 5))
    let wd = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 7000, hkActiveKcal: 400, hkWorkouts: [hkWalk], activities: [mWalk]))
    check(wd.activities.first { $0.id == "mw" }?.status == .excluded && near(wd.tdee, (bmr + 400) * 1.1, 1), "Health yürüyüşü + manuel yürüyüş bir kez")

    // MARK: 7) Kaydedilemeyen hareket ve tamamlanmamış gün
    // Yalnızca iPhone (aktif enerji ≈ adım enerjisi): yaşam payı eklenir
    let phone = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 6000, hkActiveKcal: step(6000)))
    check(phone.method == .health && near(phone.unrecordedAllowance, bmr * 0.10, 0.5), "telefon-yalnız gün: kaydedilemeyen hareket payı")
    check(near(phone.movement.kcal, step(6000) + bmr * 0.10, 0.5), "hareket = Health + pay")
    // Saat takılı (aktif enerji yüksek): pay eklenmez (zaten kayıtlı)
    check(EnergyCalculator.day(DayEnergyInput(profile: p, phase: .complete, hkSteps: 6000, hkActiveKcal: 500)).unrecordedAllowance == 0, "saatli gün: pay yok")
    // Sabah erken: neredeyse tüm gün öngörülür
    let early = EnergyCalculator.day(DayEnergyInput(profile: p, phase: .inProgress(elapsedFraction: 6.0 / 24), hkSteps: 300, hkActiveKcal: 40,
                                                    typicalMovement: 380, typicalMovementDays: 9))
    check(EnergyCalculator.wakingShareElapsed(6.0 / 24) == 0 && near(early.projectedMovement, early.movement.kcal + 380), "07:00 öncesi: beklenen hareketin tamamı eklenir")
    check(early.projectionDetail?.contains("9 tam gün") == true, "öngörü kaynağı açıklandı")

    // MARK: 8) Rekompozisyon: ölçülü açık, aşırı düşük hedef yok
    let r1 = CalorieTargets.target(tdee: 2500, bmr: bmr, sex: .male, goal: .recomp)
    check(r1.goalDeficit == 250 && r1.recommended == 2250 && r1.maxDeficitRatio == 0.15, "rekomp %10 açık")
    let r2 = CalorieTargets.target(tdee: 2500, bmr: bmr, sex: .male, goal: .recomp, estimatedExerciseKcal: 600, adjustment: -300)
    check(r2.capApplied && r2.recommended == 2130, "rekomp toplam açık %15'i aşmaz (\(r2.recommended))")
    let r3 = CalorieTargets.target(tdee: 1900, bmr: bmr, sex: .male, goal: .recomp)
    check(r3.floorApplied && Double(r3.recommended) >= bmr * 1.1, "rekomp alt sınırı BMR × 1,1 (\(r3.recommended))")
    let f1 = CalorieTargets.target(tdee: 3000, bmr: bmr, sex: .male, goal: .fatLoss, estimatedExerciseKcal: 1000, adjustment: -400)
    check(f1.capApplied && f1.recommended == 2250, "yağ kaybında da %25 sınırı")

    // MARK: 9) Şeffaf açıklama
    let full = DayEnergyInput(profile: p, weightSource: "son ölçüm (10 Haz)", phase: .complete, hkSteps: 9000, hkActiveKcal: 600,
                              hkRestingKcal: 2000, hkActiveHourly: { var h = Array(repeating: 10.0, count: 24); h[18] = 120; return h }(),
                              stepEntries: [ManualStepInput(id: "x", steps: 1000)], activities: [strength])
    let fr = EnergyCalculator.day(full)
    let tg = CalorieTargets.target(tdee: fr.tdee, bmr: fr.bmr, sex: .male, goal: .recomp, estimatedExerciseKcal: fr.estimatedExerciseKcal)
    let sections = EnergyExplainer.explain(input: full, result: fr, target: tg)
    let titles = sections.map(\.title)
    check(["Profil ve kilo", "Dinlenme enerjisi", "Adımlar", "Günlük hareket (spor hariç)", "Spor ve aktiviteler", "Toplam harcama (TDEE)", "Kalori hedefi"]
            .allSatisfy(titles.contains), "açıklama bölümleri: \(titles)")
    let rows = sections.flatMap(\.rows)
    check(rows.contains { $0.formula?.contains("10 × 80 kg + 6,25 × 177 cm − 5 × 30 yaş + 5") == true }, "Mifflin formülü sayılarla")
    check(rows.contains { $0.source == "son ölçüm (10 Haz)" }, "kilo kaynağı")
    check(rows.contains { $0.label.contains("Fark") }, "formül/Health farkı satırı")
    check(rows.contains { $0.note?.contains("Apple Health'te kayıtlı 120") == true }, "mükerrer düşüm açıklaması")
    check(rows.contains { $0.formula?.contains("adım ×") == true }, "adım formülü")
    check(!rows.contains { ($0.source ?? "").contains("ölçülen") }, "hiçbir kaynak 'ölçülen' değil")
}

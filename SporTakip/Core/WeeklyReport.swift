import Foundation

/// Haftalık rapor için bir günün özeti (EnergyDay'den üretilir; saf veri, test edilebilir)
public struct ReportDay: Equatable {
    public var date: Date
    public var isComplete: Bool
    public var tdee: Double
    public var ree: Double
    public var movement: Double
    public var exercise: Double
    public var estimatedExercise: Double
    public var tef: Double
    public var target: Int
    public var steps: Double?
    public var method: EnergyMethod
    public var isTrainingDay: Bool
    public var minutesByKind: [ActivityKind: Int]

    public init(date: Date, isComplete: Bool, tdee: Double, ree: Double, movement: Double, exercise: Double,
                estimatedExercise: Double = 0, tef: Double, target: Int, steps: Double?, method: EnergyMethod,
                isTrainingDay: Bool, minutesByKind: [ActivityKind: Int] = [:]) {
        self.date = date; self.isComplete = isComplete; self.tdee = tdee; self.ree = ree; self.movement = movement
        self.exercise = exercise; self.estimatedExercise = estimatedExercise; self.tef = tef; self.target = target
        self.steps = steps; self.method = method; self.isTrainingDay = isTrainingDay; self.minutesByKind = minutesByKind
    }
}

public struct WeeklyReport: Equatable {
    public struct DayExtreme: Equatable {
        public var date: Date
        public var tdee: Double
    }

    public var weekStart: Date
    public var weekEnd: Date
    /// Analize giren (tamamlanmış) gün sayısı
    public var analyzedDays: Int
    public var daysInWeek: Int
    public var isWeekComplete: Bool
    /// Apple Health ölçümüyle hesaplanan gün sayısı (kalanı tahmin)
    public var healthDays: Int

    public var averageTDEE: Double?
    public var averageREE: Double?
    public var averageMovement: Double?
    public var averageExercise: Double?
    public var averageTEF: Double?
    public var averageTarget: Double?
    public var highest: DayExtreme?
    public var lowest: DayExtreme?

    public var trainingDays: Int
    public var restDays: Int
    public var averageTrainingDayTDEE: Double?
    public var averageRestDayTDEE: Double?

    public var averageSteps: Double?
    public var stepDays: Int
    public var minutesByKind: [(kind: ActivityKind, minutes: Int)]
    public var totalActivityMinutes: Int

    public var previousAverageTDEE: Double?
    public var previousAverageSteps: Double?
    public var weightChange: Double?
    public var waistChange: Double?

    /// Gelecek hafta için önerilen günlük alım (ortalama gün)
    public var nextWeekTarget: CalorieTarget?
    /// Antrenman / dinlenme günü için ayrı öneri (veri varsa)
    public var nextWeekTrainingDayTarget: Int?
    public var nextWeekRestDayTarget: Int?
    public var findings: [String]

    public var tdeeChangeFromPrevious: Double? {
        guard let a = averageTDEE, let b = previousAverageTDEE else { return nil }
        return a - b
    }

    public static func == (l: WeeklyReport, r: WeeklyReport) -> Bool {
        l.weekStart == r.weekStart && l.analyzedDays == r.analyzedDays && l.averageTDEE == r.averageTDEE
            && l.findings == r.findings && l.nextWeekTarget == r.nextWeekTarget
    }
}

public enum WeeklyReportBuilder {
    /// En az bu kadar tamamlanmış gün yoksa önceki hafta da ortalamaya katılır
    public static let minDaysForOwnAverage = 4

    static func mean(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

    /// - Parameters:
    ///   - days: Raporlanan haftanın günleri (gelecek günler verilmemeli; bugün `isComplete: false`)
    ///   - previous: Önceki haftanın günleri (karşılaştırma ve az veri olduğunda harmanlama için)
    public static func build(weekStart: Date, weekEnd: Date, days: [ReportDay], previous: [ReportDay],
                             profile: ProfileData, bmr: Double, adjustment: Double,
                             weightChange: Double?, waistChange: Double?, trendReasons: [String] = []) -> WeeklyReport {
        let complete = days.filter(\.isComplete)
        let prevComplete = previous.filter(\.isComplete)
        let training = complete.filter(\.isTrainingDay)
        let rest = complete.filter { !$0.isTrainingDay }
        let stepValues = complete.compactMap(\.steps)

        var minutes: [ActivityKind: Int] = [:]
        for d in complete { for (k, m) in d.minutesByKind { minutes[k, default: 0] += m } }
        let sortedMinutes = minutes.map { (kind: $0.key, minutes: $0.value) }.sorted { $0.minutes > $1.minutes }

        let avgTDEE = mean(complete.map(\.tdee))
        let prevTDEE = mean(prevComplete.map(\.tdee))
        let hi = complete.max { $0.tdee < $1.tdee }.map { WeeklyReport.DayExtreme(date: $0.date, tdee: $0.tdee) }
        let lo = complete.min { $0.tdee < $1.tdee }.map { WeeklyReport.DayExtreme(date: $0.date, tdee: $0.tdee) }

        // Gelecek hafta için temel: bu haftanın tam günleri; az veri varsa önceki haftayla harmanlanır
        let basisDays = complete.count >= minDaysForOwnAverage ? complete : complete + prevComplete
        var findings: [String] = []
        var nextTarget: CalorieTarget?
        var trainingTarget: Int?
        var restTarget: Int?
        if let basis = mean(basisDays.map(\.tdee)) {
            let est = mean(basisDays.map(\.estimatedExercise)) ?? 0
            nextTarget = CalorieTargets.target(tdee: basis, bmr: bmr, sex: profile.sex, goal: profile.goal,
                                               estimatedExerciseKcal: est, adjustment: adjustment)
            let tr = basisDays.filter(\.isTrainingDay), rs = basisDays.filter { !$0.isTrainingDay }
            if tr.count >= 2, rs.count >= 2, let t = mean(tr.map(\.tdee)), let r = mean(rs.map(\.tdee)) {
                trainingTarget = CalorieTargets.target(tdee: t, bmr: bmr, sex: profile.sex, goal: profile.goal,
                                                       estimatedExerciseKcal: mean(tr.map(\.estimatedExercise)) ?? 0,
                                                       adjustment: adjustment).recommended
                restTarget = CalorieTargets.target(tdee: r, bmr: bmr, sex: profile.sex, goal: profile.goal,
                                                   adjustment: adjustment).recommended
            }
            if basisDays.count > complete.count {
                findings.append("Bu hafta yalnızca \(complete.count) tamamlanmış gün var; öneri önceki haftayla birlikte \(basisDays.count) güne dayanıyor.")
            }
        } else {
            findings.append("Bu hafta için tamamlanmış gün yok; rapor için en az bir gün geçmeli.")
        }

        if let a = avgTDEE, let p = prevTDEE {
            let diff = a - p
            if abs(diff) >= 100 {
                findings.append(String(format: "Ortalama günlük harcama önceki haftaya göre %@%d kcal %@.",
                                       diff > 0 ? "+" : "−", Int(abs(diff).rounded()), diff > 0 ? "arttı" : "azaldı"))
            } else {
                findings.append("Ortalama günlük harcama önceki haftaya yakın (fark \(Int(diff.rounded())) kcal).")
            }
        }
        if let h = hi, let l = lo, h.tdee - l.tdee >= 300 {
            findings.append("Günler arasında \(Int((h.tdee - l.tdee).rounded())) kcal fark var; aktif günlerde biraz daha, dinlenme günlerinde biraz daha az yemek mantıklı.")
        }
        if let s = mean(stepValues) {
            if s < 5000 { findings.append("Günlük ortalama adım \(Int(s)); masa başı çalışmaya karşı gün içine kısa yürüyüşler eklemek harcamayı artırır.") }
            else if s >= 8000 { findings.append("Günlük ortalama adım \(Int(s)); hareket seviyen iyi.") }
        }
        if let ex = mean(complete.map(\.exercise)), let t = avgTDEE, t > 0 {
            findings.append(String(format: "Harcamanın yaklaşık %%%d'i spor ve antrenmanlardan geliyor.", Int((ex / t * 100).rounded())))
        }
        let healthDays = complete.filter { $0.method == .health }.count
        if !complete.isEmpty, healthDays < complete.count {
            findings.append("\(complete.count - healthDays) gün Apple Health enerji verisi olmadan tahmin edildi; bu günlerde belirsizlik daha yüksek.")
        }
        if let w = weightChange {
            findings.append(String(format: "Hafta içinde kilo değişimi: %+.1f kg.", w))
        }
        if let wc = waistChange {
            findings.append(String(format: "Bel çevresi değişimi: %+.1f cm.", wc))
        }
        findings += trendReasons

        return WeeklyReport(weekStart: weekStart, weekEnd: weekEnd, analyzedDays: complete.count, daysInWeek: 7,
                            isWeekComplete: complete.count == 7, healthDays: healthDays,
                            averageTDEE: avgTDEE, averageREE: mean(complete.map(\.ree)), averageMovement: mean(complete.map(\.movement)),
                            averageExercise: mean(complete.map(\.exercise)), averageTEF: mean(complete.map(\.tef)),
                            averageTarget: mean(complete.map { Double($0.target) }), highest: hi, lowest: lo,
                            trainingDays: training.count, restDays: rest.count,
                            averageTrainingDayTDEE: mean(training.map(\.tdee)), averageRestDayTDEE: mean(rest.map(\.tdee)),
                            averageSteps: mean(stepValues), stepDays: stepValues.count,
                            minutesByKind: sortedMinutes, totalActivityMinutes: sortedMinutes.reduce(0) { $0 + $1.minutes },
                            previousAverageTDEE: prevTDEE, previousAverageSteps: mean(prevComplete.compactMap(\.steps)),
                            weightChange: weightChange, waistChange: waistChange,
                            nextWeekTarget: nextTarget, nextWeekTrainingDayTarget: trainingTarget, nextWeekRestDayTarget: restTarget,
                            findings: findings)
    }

    /// Paylaşılabilir düz metin rapor
    public static func text(_ r: WeeklyReport, goal: FitnessGoal, dayFormatter: (Date) -> String) -> String {
        func k(_ v: Double?) -> String { v.map { "\(EnergyMath.round10($0)) kcal" } ?? "veri yok" }
        var lines: [String] = []
        lines.append("SporTakip haftalık enerji raporu")
        lines.append("\(dayFormatter(r.weekStart)) – \(dayFormatter(r.weekEnd))" + (r.isWeekComplete ? "" : " (devam ediyor, \(r.analyzedDays) gün)"))
        lines.append("Hedef: \(goal.title)")
        lines.append("")
        lines.append("Ortalama günlük harcama: \(k(r.averageTDEE))")
        lines.append("  Dinlenme: \(k(r.averageREE)) · Günlük hareket: \(k(r.averageMovement)) · Spor: \(k(r.averageExercise)) · TEF: \(k(r.averageTEF))")
        if let h = r.highest, let l = r.lowest {
            lines.append("En yüksek: \(dayFormatter(h.date)) \(k(h.tdee)) · En düşük: \(dayFormatter(l.date)) \(k(l.tdee))")
        }
        lines.append("Antrenman/spor günü: \(r.trainingDays) (ort. \(k(r.averageTrainingDayTDEE))) · Dinlenme günü: \(r.restDays) (ort. \(k(r.averageRestDayTDEE)))")
        lines.append("Ortalama adım: " + (r.averageSteps.map { "\(Int($0.rounded())) (\(r.stepDays) gün)" } ?? "veri yok"))
        if !r.minutesByKind.isEmpty {
            lines.append("Aktiviteler: " + r.minutesByKind.map { "\($0.kind.title) \($0.minutes) dk" }.joined(separator: ", "))
        }
        lines.append("Ortalama kalori hedefi: \(k(r.averageTarget))")
        if let t = r.nextWeekTarget {
            lines.append("")
            lines.append("Gelecek hafta önerilen günlük alım: \(t.recommended) kcal (harcama ~\(t.maintenance), açık \(t.totalDeficit))")
            if let tr = r.nextWeekTrainingDayTarget, let rs = r.nextWeekRestDayTarget {
                lines.append("  Antrenman günü ~\(tr) kcal · Dinlenme günü ~\(rs) kcal")
            }
        }
        if !r.findings.isEmpty {
            lines.append("")
            lines.append("Değerlendirme:")
            lines += r.findings.map { "• " + $0 }
        }
        lines.append("")
        lines.append("Tüm enerji değerleri tahminidir.")
        return lines.joined(separator: "\n")
    }
}

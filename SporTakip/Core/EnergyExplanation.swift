import Foundation

/// "Nasıl hesaplandı?" ekranı için şeffaf döküm: kullanılan bütün değerler, kaynakları ve formüller.
public struct ExplanationRow: Equatable, Identifiable {
    public var id: String { label + value }
    public var label: String
    public var value: String
    public var source: String?
    public var formula: String?
    public var note: String?
    /// Toplama girmeyen satırlar (ör. mükerrer, plan dışı) soluk gösterilir
    public var counted: Bool

    public init(_ label: String, _ value: String, source: String? = nil, formula: String? = nil, note: String? = nil, counted: Bool = true) {
        self.label = label; self.value = value; self.source = source; self.formula = formula; self.note = note; self.counted = counted
    }
}

public struct ExplanationSection: Equatable, Identifiable {
    public var id: String { title }
    public var title: String
    public var rows: [ExplanationRow]
    public var footer: String?
}

public enum EnergyExplainer {
    static func kcal(_ v: Double) -> String { "\(Int(v.rounded())) kcal" }
    static func pct(_ v: Double) -> String { "%\(Int((v * 100).rounded()))" }

    static func status(_ c: EnergyComponent) -> String? {
        switch c.status {
        case .counted: return nil
        case .planned: return "planlanan – öngörüye eklendi"
        case .includedInHealth: return "Apple Health aktif enerjisine dahil – ayrıca eklenmedi"
        case .excluded: return "toplama eklenmedi"
        case .insideActivity: return "spor kaydının içinde – ayrıca eklenmedi"
        }
    }

    public static func explain(input: DayEnergyInput, result r: DayEnergyResult, target t: CalorieTarget) -> [ExplanationSection] {
        let p = input.profile
        var out: [ExplanationSection] = []

        // 1) Profil
        out.append(ExplanationSection(title: "Profil ve kilo", rows: [
            ExplanationRow("Yaş / cinsiyet", "\(p.age) · \(p.sex.title)", source: "profil"),
            ExplanationRow("Boy", "\(EnergyCalculator.fmt(p.heightCm)) cm", source: "profil"),
            ExplanationRow("Kilo", "\(EnergyCalculator.fmt(input.weightKg)) kg", source: input.weightSource),
            ExplanationRow("Hedef", p.goal.title, source: "profil"),
            ExplanationRow("Günlük yaşam / iş", "\(p.activityLevel.title) · \(p.occupation.title)", source: "profil"),
        ], footer: nil))

        // 2) Dinlenme enerjisi
        let rs = r.resting
        var restRows = [ExplanationRow("Mifflin-St Jeor (BMR)", kcal(rs.formulaKcal), source: "formül",
                                       formula: RestingEnergy.mifflinFormula(weightKg: input.weightKg, heightCm: p.heightCm, age: p.age, sex: p.sex),
                                       counted: rs.used == .formula)]
        if let h = rs.healthKcal {
            let label = rs.used == .healthAverage || (rs.healthDays > 0) ? "Apple Health ortalaması (\(rs.healthDays) gün)" : "Apple Health (bu gün)"
            restRows.append(ExplanationRow(label, kcal(h), source: "Apple Health tahmini",
                                           note: rs.healthDays > 0 ? "Yalnızca tamamlanmış ve verisi eksiksiz günler" : nil,
                                           counted: rs.used != .formula))
        } else {
            restRows.append(ExplanationRow("Apple Health", "veri yok", source: "sıfır kabul edilmedi", counted: false))
        }
        if let d = rs.difference, let pc = rs.differencePct {
            restRows.append(ExplanationRow("Fark (Health − formül)", "\(d >= 0 ? "+" : "−")\(Int(abs(d).rounded())) kcal (%\(d >= 0 ? "+" : "−")\(Int(abs(pc).rounded())))",
                                           note: rs.isSignificant ? "Belirgin fark (≥ %10)" : "Fark küçük", counted: false))
        }
        restRows.append(ExplanationRow("Kullanılan", kcal(rs.kcal), source: r.ree.source.title, note: rs.reason))
        out.append(ExplanationSection(title: "Dinlenme enerjisi", rows: restRows,
                                      footer: "Apple Health dinlenme enerjisi de cihazın tahminidir. Formül her zaman ayrıca hesaplanır; Health değeri formülün %80–125'i dışındaysa veya eksikse formül kullanılır."))

        // 3) Adımlar
        let st = r.steps
        var stepRows = [ExplanationRow("Apple Health adımları", st.health.map { "\(Int($0.rounded()))" } ?? "veri yok",
                                       source: st.health == nil ? "sıfır kabul edilmedi" : "Apple Health")]
        stepRows.append(ExplanationRow("Manuel – günlük hareketlilik", "\(Int(st.manualMovement.rounded()))", source: "kullanıcı tahmini"))
        stepRows.append(ExplanationRow("Manuel – spor aktivitesi", "\(Int(st.manualExercise.rounded()))", source: "kullanıcı tahmini"))
        if st.manualExcluded > 0 {
            stepRows.append(ExplanationRow("Toplama eklenmeyen manuel", "\(Int(st.manualExcluded.rounded()))",
                                           note: "Apple Health antrenmanıyla aynı saatte; cihaz kaydetmiş sayıldı", counted: false))
        }
        stepRows.append(ExplanationRow("Toplam adım", st.total.map { "\(Int($0.rounded()))" } ?? "bilinmiyor",
                                       formula: "Apple Health + manuel (iki sınıf)"))
        for c in r.stepComponents {
            stepRows.append(ExplanationRow(c.label, kcal(c.kcal), source: c.source.title, formula: c.formula,
                                           note: [c.detail, status(c)].compactMap { $0 }.joined(separator: " · "), counted: c.isCounted || c.status == .counted))
        }
        out.append(ExplanationSection(title: "Adımlar", rows: stepRows,
                                      footer: "Manuel adımlar kendiliğinden spora sayılmaz; sınıfını sen seçersin. Saat girilen kayıtlar Apple Health antrenmanları ve aktivitelerle karşılaştırılır."))

        // 4) Günlük hareket
        var moveRows: [ExplanationRow] = [ExplanationRow("Yöntem", r.method.title)]
        switch r.method {
        case .health:
            moveRows.append(ExplanationRow("Apple Health aktif enerjisi", kcal(input.hkActiveKcal ?? 0), source: "Apple Health tahmini"))
            let hkW = input.hkWorkouts.compactMap(\.activeKcal).reduce(0, +)
            if hkW > 0 { moveRows.append(ExplanationRow("− Apple Health antrenmanları", kcal(hkW), note: "Sporlar bölümünde ayrıca, bir kez sayılır")) }
        case .steps:
            moveRows.append(ExplanationRow("Adım enerjisi", "", formula: "adım × adım uzunluğu (boy × 0,415) × 0,5 kcal/kg/km × kg"))
        case .profile:
            moveRows.append(ExplanationRow("Profil seviyesi", "", formula: "BMR × \(String(format: "%.2f", p.activityLevel.lifestyleFactor - 1)) (\(p.activityLevel.title))"))
        }
        if r.unrecordedAllowance > 0 {
            moveRows.append(ExplanationRow("Kaydedilemeyen hareket payı (tam gün)", kcal(r.unrecordedAllowance), source: "uygulama tahmini",
                                           formula: "BMR × \(String(format: "%.2f", p.occupation.livingFactor)) (\(p.occupation.title)) × (1 − spor dk / 960)",
                                           note: "Ayakta durma, ev işi gibi telefonun/saatin sayamadığı hareket"))
        }
        moveRows.append(ExplanationRow("Gerçekleşen hareket", kcal(r.movement.kcal), source: r.movement.source.title, note: r.movement.detail))
        if let pd = r.projectionDetail {
            moveRows.append(ExplanationRow("Gün sonu öngörüsü", kcal(r.projectedMovement), source: "uygulama tahmini", formula: pd,
                                           note: "Uyanık saatler 07:00–23:00 kabul edilir"))
        }
        out.append(ExplanationSection(title: "Günlük hareket (spor hariç)", rows: moveRows, footer: nil))

        // 5) Sporlar
        let acts = r.activities.filter { !$0.id.hasPrefix("steps-") }
        if !acts.isEmpty {
            out.append(ExplanationSection(title: "Spor ve aktiviteler", rows: acts.map { c in
                ExplanationRow(c.label + (c.minutes.map { " · \($0) dk" } ?? ""), kcal(c.kcal), source: c.source.title, formula: c.formula,
                               note: [c.detail, status(c)].compactMap { $0 }.joined(separator: " · "), counted: c.isCounted)
            }, footer: "Net MET: (MET − 1) × kg × saat — dinlenme enerjisi zaten ayrıca sayıldığı için 1 MET düşülür. Saatleri çakışan kayıtlar bir kez sayılır; Apple Health'in aynı saatlerde kaydettiği enerji düşülür."))
        }

        // 6) Toplam
        let exercise = r.exerciseKcal
        out.append(ExplanationSection(title: "Toplam harcama (TDEE)", rows: [
            ExplanationRow("Dinlenme", kcal(r.ree.kcal), source: r.ree.source.title),
            ExplanationRow("Günlük hareket", kcal(r.projectedMovement), source: r.isProjection ? "öngörü" : r.movement.source.title),
            ExplanationRow("Spor ve aktiviteler", kcal(exercise)),
            ExplanationRow("Besinlerin termik etkisi (TEF)", kcal(r.tef), source: "uygulama tahmini", formula: "%10 × (dinlenme + hareket + spor)"),
            ExplanationRow("TDEE", kcal(r.tdee), formula: "dinlenme + hareket + spor + TEF"),
        ], footer: nil))

        // 7) Kalori hedefi
        var targetRows = [ExplanationRow("TDEE", kcal(t.tdee)),
                          ExplanationRow("− Hedef açığı (\(p.goal.title))", kcal(t.goalDeficit), formula: CalorieTargets.goalDeficitRule(p.goal)),
                          ExplanationRow("− Tahmin güvenlik payı", kcal(t.estimateBuffer), formula: "min(200, uygulama tahmini spor kcal × %25)")]
        if t.adjustment != 0 {
            targetRows.append(ExplanationRow("+ Onaylı eğilim düzeltmesi", kcal(t.adjustment), source: "kullanıcı onayı"))
        }
        targetRows.append(ExplanationRow("Toplam açık sınırı", pct(t.maxDeficitRatio) + " TDEE", note: t.capApplied ? "Uygulandı" : "Gerekmedi",
                                         counted: t.capApplied))
        targetRows.append(ExplanationRow("Alt sınır", kcal(t.floor),
                                         formula: p.goal == .fatLoss ? "max(BMR, \(p.sex == .male ? 1500 : 1200))" : "max(BMR × 1,1, \(p.sex == .male ? 1500 : 1200))",
                                         note: t.floorApplied ? "Uygulandı" : "Gerekmedi", counted: t.floorApplied))
        targetRows.append(ExplanationRow("Önerilen alım", "\(t.recommended) kcal", formula: "10 kcal'e yuvarlanır"))
        out.append(ExplanationSection(title: "Kalori hedefi", rows: targetRows,
                                      footer: "Hedef açık, toplam açık sınırı ve alt sınır birlikte uygulanır; hedef aşırı düşmez."))

        if !r.notes.isEmpty {
            out.append(ExplanationSection(title: "Notlar", rows: r.notes.map { ExplanationRow($0, "", counted: true) }, footer: nil))
        }
        return out
    }
}

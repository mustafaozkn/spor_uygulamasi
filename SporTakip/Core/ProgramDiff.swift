import Foundation

/// Program güncellemesinde eski ve yeni versiyon arasındaki farklar (ön izleme için).
public struct ProgramDiff: Equatable {
    public enum Kind: String, Equatable { case added, removed, changed, moved }

    public struct Line: Equatable, Identifiable {
        public var kind: Kind
        public var text: String
        public var id: String { "\(kind.rawValue)|\(text)" }
    }

    public struct DaySection: Equatable, Identifiable {
        public var dayId: String
        public var title: String
        /// Gün tamamen eklendiyse/çıkarıldıysa
        public var status: Kind?
        public var lines: [Line]
        public var id: String { dayId }
    }

    public var programLines: [Line]
    public var days: [DaySection]

    public var isEmpty: Bool { programLines.isEmpty && days.allSatisfy { $0.lines.isEmpty && $0.status == nil } }
    public var changeCount: Int { programLines.count + days.reduce(0) { $0 + max($1.lines.count, $1.status == nil ? 0 : 1) } }

    public static func compute(old: ProgramDraft, new: ProgramDraft, unit: WeightUnit = .kg) -> ProgramDiff {
        var program: [Line] = []
        func change(_ label: String, _ a: String, _ b: String) {
            if a != b { program.append(Line(kind: .changed, text: "\(label): \(a.isEmpty ? "–" : a) → \(b.isEmpty ? "–" : b)")) }
        }
        change("Ad", old.name, new.name)
        change("Açıklama", old.description, new.description)
        change("Haftalık gün", daysText(old), daysText(new))
        change("Kategori", old.category, new.category)
        change("Ağırlık birimi", old.weightUnit, new.weightUnit)
        let oldOrder = old.workouts.map(\.id), newOrder = new.workouts.map(\.id)
        let common = newOrder.filter { id in oldOrder.contains { $0.caseInsensitiveCompare(id) == .orderedSame } }
        let oldCommon = oldOrder.filter { id in newOrder.contains { $0.caseInsensitiveCompare(id) == .orderedSame } }
        if common.map({ $0.lowercased() }) != oldCommon.map({ $0.lowercased() }) {
            program.append(Line(kind: .moved, text: "Gün sırası: \(oldOrder.joined(separator: "-")) → \(newOrder.joined(separator: "-"))"))
        }

        var sections: [DaySection] = []
        for w in new.workouts {
            guard let o = old.workouts.first(where: { $0.id.caseInsensitiveCompare(w.id) == .orderedSame }) else {
                sections.append(DaySection(dayId: w.id, title: "\(w.id) · \(w.name)", status: .added,
                                           lines: w.exercises.map { Line(kind: .added, text: "\($0.name) \($0.targetText)") }))
                continue
            }
            var lines: [Line] = []
            if o.name != w.name { lines.append(Line(kind: .changed, text: "Gün adı: \(o.name) → \(w.name)")) }
            lines += exerciseLines(old: o.exercises, new: w.exercises, unit: unit)
            sections.append(DaySection(dayId: w.id, title: "\(w.id) · \(w.name)", status: nil, lines: lines))
        }
        for o in old.workouts where !new.workouts.contains(where: { $0.id.caseInsensitiveCompare(o.id) == .orderedSame }) {
            sections.append(DaySection(dayId: o.id, title: "\(o.id) · \(o.name)", status: .removed,
                                       lines: o.exercises.map { Line(kind: .removed, text: $0.name) }))
        }
        return ProgramDiff(programLines: program, days: sections)
    }

    static func daysText(_ d: ProgramDraft) -> String {
        switch (d.daysPerWeekMin, d.daysPerWeekMax) {
        case let (a?, b?): return a == b ? "\(a)" : "\(a)-\(b)"
        case let (a?, nil): return "\(a)"
        case let (nil, b?): return "\(b)"
        default: return ""
        }
    }

    static func exerciseLines(old: [DraftExercise], new: [DraftExercise], unit: WeightUnit) -> [Line] {
        var lines: [Line] = []
        // Eşleştirme: önce entry_id, sonra exercise_id
        var matches: [(old: DraftExercise, new: DraftExercise)] = []
        var usedOld = Set<String>()
        for n in new {
            if let o = old.first(where: { $0.entryId == n.entryId && !usedOld.contains($0.entryId) })
                ?? old.first(where: { $0.exerciseId == n.exerciseId && !usedOld.contains($0.entryId) }) {
                matches.append((o, n)); usedOld.insert(o.entryId)
            } else {
                lines.append(Line(kind: .added, text: "\(n.name) \(n.targetText)"))
            }
        }
        for o in old where !usedOld.contains(o.entryId) {
            lines.append(Line(kind: .removed, text: o.name))
        }
        for (o, n) in matches {
            var fields: [String] = []
            if o.exerciseId != n.exerciseId { fields.append("hareket \(o.name) → \(n.name)") }
            else if o.name != n.name { fields.append("ad \(o.name) → \(n.name)") }
            if o.targetText != n.targetText { fields.append("\(o.targetText) → \(n.targetText)") }
            if o.warmupSets != n.warmupSets { fields.append("ısınma \(o.warmupSets) → \(n.warmupSets)") }
            if o.restSeconds != n.restSeconds { fields.append("dinlenme \(o.restSeconds) → \(n.restSeconds) sn") }
            if o.targetRIR != n.targetRIR { fields.append("RIR \(o.targetRIR.map(WeightFormat.string) ?? "–") → \(n.targetRIR.map(WeightFormat.string) ?? "–")") }
            if o.targetWeight != n.targetWeight {
                fields.append("hedef ağırlık \(UnitFormat.weight(o.targetWeight, unit: unit)) → \(UnitFormat.weight(n.targetWeight, unit: unit))")
            }
            if o.equipment != n.equipment { fields.append("ekipman \(o.equipment.displayName) → \(n.equipment.displayName)") }
            if o.alternatives != n.alternatives { fields.append("alternatifler güncellendi") }
            if o.muscleGroup != n.muscleGroup { fields.append("kas grubu \(o.muscleGroup) → \(n.muscleGroup)") }
            if o.notes != n.notes { fields.append("not güncellendi") }
            if !fields.isEmpty { lines.append(Line(kind: .changed, text: "\(n.name): " + fields.joined(separator: ", "))) }
        }
        // Sıra değişikliği (yalnızca eşleşen hareketler arasında)
        let oldSeq = old.filter { o in matches.contains { $0.old.entryId == o.entryId } }.map(\.entryId)
        let newSeq = matches.map(\.old.entryId)
        if oldSeq != newSeq {
            for (i, m) in matches.enumerated() {
                if let from = oldSeq.firstIndex(of: m.old.entryId), from != i {
                    lines.append(Line(kind: .moved, text: "\(m.new.name): \(from + 1). sıradan \(i + 1). sıraya"))
                }
            }
        }
        return lines
    }
}

import Foundation

/// Ağırlık birimi. Veritabanında ağırlıklar HER ZAMAN kg olarak saklanır;
/// arayüz seçilen birimde gösterir ve kullanıcı girişini kg'a çevirir.
public enum WeightUnit: String, CaseIterable, Codable, Identifiable {
    case kg, lb

    public var id: String { rawValue }
    public static let kgPerLb = 0.45359237

    public var symbol: String { rawValue }

    /// kg → bu birim
    public func fromKg(_ kg: Double) -> Double {
        self == .kg ? kg : kg / Self.kgPerLb
    }

    /// bu birim → kg
    public func toKg(_ value: Double) -> Double {
        self == .kg ? value : value * Self.kgPerLb
    }

    /// Varsayılan artış adımı (bu birimde)
    public func defaultIncrement(for eq: Equipment) -> Double {
        switch self {
        case .kg: return eq.defaultIncrement
        case .lb:
            switch eq {
            case .dumbbell, .kettlebell: return 5
            default: return 5
            }
        }
    }

    public static func parse(_ raw: String?) -> WeightUnit? {
        guard let r = raw?.trimmingCharacters(in: .whitespaces).lowercased() else { return nil }
        switch r {
        case "kg", "kgs", "kilogram": return .kg
        case "lb", "lbs", "pound", "pounds": return .lb
        default: return nil
        }
    }
}

/// Birim farkındalıklı biçimlendirme. `unit` verilmezse kg kullanılır.
public enum UnitFormat {
    /// kg değerini birimde, sembolsüz biçimlendirir ("32,5")
    public static func number(_ kg: Double, unit: WeightUnit) -> String {
        WeightFormat.string(roundForDisplay(unit.fromKg(kg)))
    }

    /// "32,5 kg" / "71,5 lb"
    public static func weight(_ kg: Double, unit: WeightUnit) -> String {
        "\(number(kg, unit: unit)) \(unit.symbol)"
    }

    public static func weight(_ kg: Double?, unit: WeightUnit) -> String {
        guard let kg else { return "–" }
        return weight(kg, unit: unit)
    }

    /// Hacim (kg × tekrar) gösterimi; 10.000'den büyükse "t"/"klb"
    public static func volume(_ kg: Double, unit: WeightUnit) -> String {
        let v = unit.fromKg(kg)
        if v >= 10_000 {
            let s = String(format: "%.1f", v / 1000).replacingOccurrences(of: ".", with: ",")
            return unit == .kg ? "\(s) t" : "\(s) klb"
        }
        return "\(Int(v.rounded())) \(unit.symbol)"
    }

    /// Kullanıcı girişini (bu birimde) kg'a çevirir.
    public static func parseToKg(_ text: String, unit: WeightUnit) -> Double? {
        WeightFormat.parse(text).map { unit.toKg($0) }
    }

    /// lb ↔ kg dönüşümünde oluşan 20,4116... gibi değerleri gösterim için 2 haneye yuvarlar.
    public static func roundForDisplay(_ v: Double) -> Double { (v * 100).rounded() / 100 }
}

/// Bir hareket için kullanılabilir ağırlıklar: açık liste veya sabit adım.
public struct WeightOptions: Equatable {
    /// kg cinsinden, artan sırada kullanılabilir ağırlıklar (boşsa adım kullanılır)
    public var available: [Double]
    /// kg cinsinden artış adımı
    public var step: Double

    public init(available: [Double] = [], step: Double) {
        self.available = Array(Set(available.filter { $0 >= 0 })).sorted()
        self.step = step > 0 ? step : 2.5
    }

    /// `weight`'ten büyük ilk kullanılabilir ağırlık
    public func next(above weight: Double) -> Double? {
        if !available.isEmpty { return available.first { $0 > weight + 0.001 } }
        return Self.round(weight + step)
    }

    /// `weight`'ten küçük ilk kullanılabilir ağırlık
    public func next(below weight: Double) -> Double? {
        if !available.isEmpty { return available.last { $0 < weight - 0.001 } }
        let v = weight - step
        return v > 0 ? Self.round(v) : nil
    }

    /// En yakın kullanılabilir ağırlık
    public func nearest(_ weight: Double) -> Double {
        guard !available.isEmpty else { return weight }
        return available.min { abs($0 - weight) < abs($1 - weight) } ?? weight
    }

    /// Hedef ağırlığa (ör. %5-10 düşüş) en yakın, `weight`'ten küçük seçenek
    public func reduced(from weight: Double, byFraction fraction: Double) -> Double? {
        let target = weight * (1 - fraction)
        if !available.isEmpty {
            let lower = available.filter { $0 < weight - 0.001 }
            return lower.min { abs($0 - target) < abs($1 - target) }
        }
        // Adıma yuvarla, en az bir adım düşür
        let steps = max(1, ((weight - target) / step).rounded())
        let v = weight - steps * step
        return v > 0 ? Self.round(v) : nil
    }

    static func round(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }

    /// Ağırlık listesini çözer (birimdeki değerler). Değerler boşluk, satır sonu veya `;` ile ayrılır;
    /// ondalık için virgül kullanılabilir: "5 7,5 10". Nokta ondalık kullanılıyorsa virgül ayırıcıdır: "5,7.5,10".
    public static func parseList(_ text: String) -> [Double] {
        var out: [Double] = []
        for token in text.split(whereSeparator: { $0 == ";" || $0 == "\n" || $0 == " " || $0 == "|" }) {
            let parts: [Substring] = token.contains(".") ? token.split(separator: ",") : [token]
            for p in parts {
                let trimmed = String(p).trimmingCharacters(in: CharacterSet(charactersIn: ","))
                if let v = WeightFormat.parse(trimmed), v >= 0 { out.append(v) }
            }
        }
        return out
    }

    /// Aralıktan liste üretir (birimdeki değerler)
    public static func range(from: Double, to: Double, step: Double) -> [Double] {
        guard step > 0, to >= from else { return [] }
        var out: [Double] = []
        var v = from
        while v <= to + 0.0001 && out.count < 200 { out.append(round(v)); v += step }
        return out
    }
}

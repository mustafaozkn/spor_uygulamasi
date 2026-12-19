import SwiftUI
import UniformTypeIdentifiers

// MARK: - Buton stilleri (tek elle kullanım için büyük dokunma alanları)

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = .accentColor
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(.white)
            .background(tint.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(Color.accentColor)
            .background(Color.accentColor.opacity(configuration.isPressed ? 0.22 : 0.12),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

/// Liste içinde az yer kaplayan ikincil düğme (ör. "Set ekle")
struct CompactButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 36)
            .foregroundStyle(Color.accentColor)
            .background(Color.accentColor.opacity(configuration.isPressed ? 0.20 : 0.10),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == CompactButtonStyle {
    static var compact: CompactButtonStyle { CompactButtonStyle() }
}

/// Antrenman başlığındaki küçük özet kutusu
struct CompactStat: View {
    var title: String
    var value: String
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Text(title)
                if let detail { Text("· \(detail)") }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            Text(value)
                .font(.headline.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Kart

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct StatTile: View {
    var title: String
    var value: String
    var systemImage: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                if let systemImage { Image(systemName: systemImage).font(.caption) }
                Text(title).font(.caption)
            }
            .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct Pill: View {
    var text: String
    var color: Color = .accentColor
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: Capsule())
    }
}

struct EmptyStateView: View {
    var systemImage: String
    var title: String
    var message: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage).font(.system(size: 40)).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Dışa aktarma sayfası (JSON ön izleme + paylaş + kopyala)

struct ExportSheet: View {
    var title: String
    var text: String
    var fileName: String
    var header: String? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if let header { Text(header).font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }
                ScrollView {
                    Text(text)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                HStack(spacing: 12) {
                    Button {
                        UIPasteboard.general.string = text
                        copied = true
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    } label: {
                        Label(copied ? "Kopyalandı" : "Kopyala", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(.secondary)
                    if let url = TempFile.write(text, name: fileName) {
                        ShareLink(item: url) {
                            Label("Paylaş / Kaydet", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.primary)
                    }
                }
            }
            .padding()
            .background(Color(.systemGroupedBackground))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Kapat") { dismiss() } } }
        }
    }
}

enum TempFile {
    static func write(_ text: String, name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appending(path: name)
        do {
            try Data(text.utf8).write(to: url, options: .atomic)
            return url
        } catch { return nil }
    }
}

/// .fileExporter için JSON belgesi
struct JSONFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Güvenli kapsamlı dosya okuma (Dosyalar uygulamasından seçilen dosyalar için)
enum FileReader {
    static func read(_ url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try Data(contentsOf: url)
    }
}

// MARK: - Biçimlendirme yardımcıları

enum Fmt {
    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "d MMM yyyy, EEE"
        return f
    }()

    static let shortDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "d MMM"
        return f
    }()

    static let monthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "LLLL yyyy"
        return f
    }()

    static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "HH:mm"
        return f
    }()

    static func day(_ d: Date) -> String { dayFormatter.string(from: d) }
    static func short(_ d: Date) -> String { shortDay.string(from: d) }
    static func month(_ d: Date) -> String { monthFormatter.string(from: d).capitalized(with: Locale(identifier: "tr_TR")) }
    static func time(_ d: Date) -> String { timeFormatter.string(from: d) }

    static func week(_ start: Date) -> String {
        let end = CalendarHelper.calendar.date(byAdding: .day, value: 6, to: start) ?? start
        return "\(short(start)) – \(short(end))"
    }

    static func relative(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Bugün" }
        if cal.isDateInYesterday(d) { return "Dün" }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: .now)).day ?? 0
        if days < 7 { return "\(days) gün önce" }
        return short(d)
    }

    /// Seçili ağırlık birimi (veritabanı her zaman kg)
    static var unit: WeightUnit { AppSettings.unit }

    /// kg değerini seçili birimde ve birim simgesiyle gösterir ("32,5 kg" / "71,5 lb")
    static func weight(_ kg: Double?) -> String { UnitFormat.weight(kg, unit: unit) }

    /// kg değerini seçili birimde, simgesiz gösterir ("32,5")
    static func num(_ kg: Double) -> String { UnitFormat.number(kg, unit: unit) }

    static func volume(_ kg: Double) -> String { UnitFormat.volume(kg, unit: unit) }

    /// Ağırlık farkı (kg) seçili birimde, işaretli
    static func signedWeight(_ kgDelta: Double) -> String {
        signed(UnitFormat.roundForDisplay(unit.fromKg(kgDelta)), suffix: " \(unit.symbol)")
    }

    static func seconds(_ s: Int) -> String {
        s >= 60 ? (s % 60 == 0 ? "\(s / 60) dk" : "\(s / 60) dk \(s % 60) sn") : "\(s) sn"
    }

    static func setText(_ s: SetEntry) -> String {
        let w = s.weight.map(num)
        if let d = s.durationSeconds, s.exercise?.tracking == .time || s.reps == nil {
            return w.map { "\($0) × \(seconds(d))" } ?? seconds(d)
        }
        let r: String
        if let l = s.repsLeft, let rr = s.repsRight { r = "\(l)/\(rr)" } else { r = s.reps.map(String.init) ?? "–" }
        return "\(w ?? "–") × \(r)"
    }

    static func rir(_ v: Double?) -> String? {
        guard let v else { return nil }
        return "RIR \(WeightFormat.string(v))"
    }

    static func signed(_ v: Double, suffix: String = "") -> String {
        let s = WeightFormat.string(abs(v))
        if v > 0 { return "+\(s)\(suffix)" }
        if v < 0 { return "−\(s)\(suffix)" }
        return "±0\(suffix)"
    }
}

/// Kas grubu adlarını Türkçe gösterir (JSON'da İngilizce gelebilir).
enum MuscleNames {
    static let map: [String: String] = [
        "chest": "Göğüs", "back": "Sırt", "lats": "Sırt (Lat)", "upper back": "Üst sırt", "lower back": "Bel",
        "shoulders": "Omuz", "front delts": "Ön omuz", "side delts": "Yan omuz", "rear delts": "Arka omuz",
        "quadriceps": "Ön bacak", "quads": "Ön bacak", "hamstrings": "Arka bacak", "glutes": "Kalça",
        "calves": "Baldır", "biceps": "Biceps", "triceps": "Triceps", "forearms": "Ön kol",
        "core": "Core", "abs": "Karın", "abdominals": "Karın", "obliques": "Yan karın", "traps": "Trapez",
        "adductors": "İç bacak", "abductors": "Dış kalça", "full body": "Tüm vücut", "legs": "Bacak",
    ]

    static func display(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return "Diğer" }
        return map[t.lowercased()] ?? t
    }
}

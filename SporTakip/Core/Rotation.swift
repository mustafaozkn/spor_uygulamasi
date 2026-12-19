import Foundation

/// Sıralı antrenman rotasyonu: takvimden bağımsızdır, hafta değişince sıfırlanmaz.
/// Son tamamlanan günden sonraki gün sıradaki antrenmandır.
public enum Rotation {
    /// - Parameters:
    ///   - dayIds: Programın güncel versiyonundaki gün kimlikleri (sıralı).
    ///   - lastCompletedDayId: Bu programda en son tamamlanan günün kimliği.
    /// - Returns: Sıradaki günün kimliği.
    public static func nextDayId(dayIds: [String], lastCompletedDayId: String?) -> String? {
        guard !dayIds.isEmpty else { return nil }
        guard let last = lastCompletedDayId,
              let idx = dayIds.firstIndex(where: { $0.caseInsensitiveCompare(last) == .orderedSame }) else {
            return dayIds.first
        }
        return dayIds[(idx + 1) % dayIds.count]
    }

    /// Kullanıcı sıradaki günü elle seçtiğinde, bunu sağlayacak "son tamamlanan" değeri.
    public static func lastCompletedValue(makingNext next: String, dayIds: [String]) -> String? {
        guard let idx = dayIds.firstIndex(of: next) else { return nil }
        return dayIds[(idx - 1 + dayIds.count) % dayIds.count]
    }
}

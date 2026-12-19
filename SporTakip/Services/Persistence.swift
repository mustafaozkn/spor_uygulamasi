import Foundation
import Observation
import SwiftData

/// Kaydetme hatalarını kullanıcıya bildirmek için merkezi nokta.
@Observable
final class SaveErrorCenter {
    static let shared = SaveErrorCenter()
    /// Kök ekranda uyarı olarak gösterilen son hata
    var message: String?
    /// Testler için: oluşan hataların sayısı
    @ObservationIgnored private(set) var errorCount = 0

    func report(_ error: Error, action: String) {
        errorCount += 1
        let text = "\(action) kaydedilemedi: \(error.localizedDescription)"
        print("SaveError:", text)
        if Thread.isMainThread { message = text } else { DispatchQueue.main.async { self.message = text } }
    }
}

enum Persistence {
    /// Değişiklikleri kaydeder; hata olursa kullanıcıya bildirir. Başarılıysa true.
    @discardableResult
    static func save(_ context: ModelContext, _ action: String = "Değişiklik") -> Bool {
        guard context.hasChanges else { return true }
        do {
            try context.save()
            return true
        } catch {
            SaveErrorCenter.shared.report(error, action: action)
            return false
        }
    }
}

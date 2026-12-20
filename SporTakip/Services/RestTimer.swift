import Foundation
import Observation
import UIKit
import UserNotifications

/// Set arası dinlenme sayacı. Bitiş zamanı (Date) üzerinden çalıştığı için uygulama arka
/// plana alınsa, hatta kapatılıp yeniden açılsa bile doğru kalır: durum UserDefaults'a yazılır
/// ve açılışta geri yüklenir. Arka planda bildirim gönderir, kilit ekranında Live Activity gösterir.
@MainActor
@Observable
final class RestTimer {
    private(set) var endDate: Date?
    private(set) var totalSeconds: Int = 0
    private(set) var label: String = ""
    /// Sayaç bittiğinde kısa süre "Dinlenme bitti" göstermek için
    private(set) var justFinished = false

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var notificationsRequested = false
    private let defaults: UserDefaults
    private let sideEffects: Bool
    private let notificationId = "rest-timer"

    enum Key {
        static let endDate = "restTimer.endDate"
        static let total = "restTimer.total"
        static let label = "restTimer.label"
    }

    /// - Parameters:
    ///   - defaults: Kalıcı durumun yazılacağı yer (testlerde ayrı bir suite verilir)
    ///   - sideEffects: Bildirim, titreşim ve Live Activity (testlerde kapatılır)
    init(defaults: UserDefaults = .standard, sideEffects: Bool = true, now: Date = .now) {
        self.defaults = defaults
        self.sideEffects = sideEffects
        restore(now: now)
    }

    var isRunning: Bool { endDate != nil }

    func remaining(at now: Date = .now) -> Int {
        guard let endDate else { return 0 }
        // Kaydedip geri yüklerken oluşan mikro-saniye kaymaları bir saniye fazla göstermesin
        return max(0, Int((endDate.timeIntervalSince(now) - 0.001).rounded(.up)))
    }

    func progress(at now: Date = .now) -> Double {
        guard totalSeconds > 0 else { return 0 }
        return 1 - Double(remaining(at: now)) / Double(totalSeconds)
    }

    func start(seconds: Int, label: String, now: Date = .now) {
        guard seconds > 0 else { return }
        self.label = label
        totalSeconds = seconds
        endDate = now.addingTimeInterval(TimeInterval(seconds))
        justFinished = false
        persist()
        reschedule()
        if sideEffects, let endDate { RestLiveActivity.start(start: now, end: endDate, label: label) }
    }

    func adjust(by delta: Int) {
        guard let endDate else { return }
        let newEnd = endDate.addingTimeInterval(TimeInterval(delta))
        if newEnd <= .now { skip(); return }
        self.endDate = newEnd
        totalSeconds = max(1, totalSeconds + delta)
        persist()
        reschedule()
        if sideEffects { RestLiveActivity.update(start: newEnd.addingTimeInterval(TimeInterval(-totalSeconds)), end: newEnd, label: label) }
    }

    func skip() {
        task?.cancel()
        endDate = nil
        justFinished = false
        persist()
        if sideEffects {
            clearNotifications()
            RestLiveActivity.end()
        }
    }

    // MARK: Kalıcılık

    private func persist() {
        if let endDate {
            defaults.set(endDate.timeIntervalSince1970, forKey: Key.endDate)
            defaults.set(totalSeconds, forKey: Key.total)
            defaults.set(label, forKey: Key.label)
        } else {
            defaults.removeObject(forKey: Key.endDate)
            defaults.removeObject(forKey: Key.total)
            defaults.removeObject(forKey: Key.label)
        }
    }

    /// Uygulama yeniden açıldığında süren sayacı geri yükler; süresi dolmuşsa temizler.
    func restore(now: Date = .now) {
        let t = defaults.double(forKey: Key.endDate)
        guard t > 0 else { return }
        let end = Date(timeIntervalSince1970: t)
        guard end > now else {
            endDate = nil
            persist()
            if sideEffects { RestLiveActivity.end() }
            return
        }
        endDate = end
        totalSeconds = max(1, defaults.integer(forKey: Key.total))
        label = defaults.string(forKey: Key.label) ?? ""
        // Bildirim zaten planlı; yalnızca uygulama içi bitişi yeniden kur
        task?.cancel()
        task = Task { [weak self] in
            let delay = end.timeIntervalSinceNow
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    private func reschedule() {
        task?.cancel()
        guard let endDate else { return }
        if sideEffects { scheduleNotification(at: endDate) }
        task = Task { [weak self] in
            let delay = endDate.timeIntervalSinceNow
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    private func finish() {
        endDate = nil
        justFinished = true
        persist()
        if sideEffects {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            RestLiveActivity.end(showFinished: true)
        }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            self?.justFinished = false
        }
    }

    /// Bekleyen ve bildirim merkezinde/kilit ekranında duran eski "Dinlenme bitti" bildirimlerini kaldırır.
    func clearNotifications() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationId])
        center.removeDeliveredNotifications(withIdentifiers: [notificationId])
    }

    /// Uygulama öne gelince: süren sayaç yoksa kilit ekranındaki eski bildirim ve Live Activity'leri temizle.
    func appBecameActive() {
        guard sideEffects else { return }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [notificationId])
        if endDate == nil { RestLiveActivity.end() }
    }

    private func scheduleNotification(at date: Date) {
        let center = UNUserNotificationCenter.current()
        // Yeni dinlenme başlarken önceki bildirimler gider; kilit ekranında yalnızca sonuncusu kalır
        clearNotifications()
        guard AppSettings.restNotifications else { return }
        if !notificationsRequested {
            notificationsRequested = true
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        let content = UNMutableNotificationContent()
        content.title = "Dinlenme bitti"
        content.body = label.isEmpty ? "Sıradaki sete geç." : "Sıradaki set: \(label)"
        content.sound = .default
        content.threadIdentifier = "rest-timer"
        let interval = max(1, date.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        center.add(UNNotificationRequest(identifier: notificationId, content: content, trigger: trigger))
    }
}

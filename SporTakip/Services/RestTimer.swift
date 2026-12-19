import Foundation
import Observation
import UIKit
import UserNotifications

/// Set arası dinlenme sayacı. Bitiş zamanı (Date) üzerinden çalıştığı için uygulama
/// arka plana alınsa bile doğru kalır; arka planda bildirim gönderir.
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
    private let notificationId = "rest-timer"

    var isRunning: Bool { endDate != nil }

    func remaining(at now: Date = .now) -> Int {
        guard let endDate else { return 0 }
        return max(0, Int(endDate.timeIntervalSince(now).rounded(.up)))
    }

    func progress(at now: Date = .now) -> Double {
        guard totalSeconds > 0 else { return 0 }
        return 1 - Double(remaining(at: now)) / Double(totalSeconds)
    }

    func start(seconds: Int, label: String) {
        guard seconds > 0 else { return }
        self.label = label
        totalSeconds = seconds
        endDate = Date().addingTimeInterval(TimeInterval(seconds))
        justFinished = false
        reschedule()
    }

    func adjust(by delta: Int) {
        guard let endDate else { return }
        let newEnd = endDate.addingTimeInterval(TimeInterval(delta))
        if newEnd <= .now { skip(); return }
        self.endDate = newEnd
        totalSeconds = max(1, totalSeconds + delta)
        reschedule()
    }

    func skip() {
        task?.cancel()
        endDate = nil
        justFinished = false
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationId])
    }

    private func reschedule() {
        task?.cancel()
        guard let endDate else { return }
        scheduleNotification(at: endDate)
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
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            self?.justFinished = false
        }
    }

    private func scheduleNotification(at date: Date) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationId])
        guard AppSettings.restNotifications else { return }
        if !notificationsRequested {
            notificationsRequested = true
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        let content = UNMutableNotificationContent()
        content.title = "Dinlenme bitti"
        content.body = label.isEmpty ? "Sıradaki sete geç." : "Sıradaki set: \(label)"
        content.sound = .default
        let interval = max(1, date.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        center.add(UNNotificationRequest(identifier: notificationId, content: content, trigger: trigger))
    }
}

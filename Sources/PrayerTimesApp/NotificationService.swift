import Foundation
import PrayerCore
import UserNotifications

/// Schedules local notifications at prayer time and an optional reminder before.
final class NotificationService: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var isAuthorized = false

    /// UNUserNotificationCenter crashes outside an .app bundle (e.g. `swift run`).
    private let center: UNUserNotificationCenter? =
        Bundle.main.bundleIdentifier != nil ? UNUserNotificationCenter.current() : nil

    func start() {
        guard let center else { return }
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] granted, error in
            if let error { NSLog("PrayerTimes: notification auth error: \(error.localizedDescription)") }
            DispatchQueue.main.async { self?.isAuthorized = granted }
        }
    }

    func refreshAuthorization() {
        center?.getNotificationSettings { [weak self] settings in
            let ok = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            DispatchQueue.main.async { self?.isAuthorized = ok }
        }
    }

    /// Replaces all pending notifications with ones for `prayers`.
    func schedule(_ prayers: [PrayerEntry], settings: PrayerSettings, now: Date = Date()) {
        guard let center else { return }
        center.removeAllPendingNotificationRequests()

        for prayer in prayers {
            let time = PrayerFormat.time(prayer.time)
            let stamp = Int(prayer.time.timeIntervalSince1970)

            if settings.notifyAtPrayerTime, prayer.time > now {
                add(id: "prayer-\(prayer.name.rawValue)-\(stamp)",
                    title: "\(prayer.name.label) · \(time)",
                    body: "It's time for \(prayer.name.label).",
                    at: prayer.time)
            }

            if settings.reminderMinutes > 0 {
                let reminderTime = prayer.time.addingTimeInterval(TimeInterval(-settings.reminderMinutes * 60))
                if reminderTime > now {
                    add(id: "reminder-\(prayer.name.rawValue)-\(stamp)",
                        title: "\(prayer.name.label) in \(settings.reminderMinutes) min",
                        body: "\(prayer.name.label) is at \(time).",
                        at: reminderTime)
                }
            }
        }
    }

    private func add(id: String, title: String, body: String, at date: Date) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        center?.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { error in
            if let error { NSLog("PrayerTimes: failed to schedule \(id): \(error.localizedDescription)") }
        }
    }

    // Show banners even though the app is technically "active".
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

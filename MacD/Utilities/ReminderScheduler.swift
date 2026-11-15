import Foundation
import UserNotifications

/// Schedules local notifications for due reminders. v1.1.
@MainActor
final class ReminderScheduler {
    static let shared = ReminderScheduler()

    private init() {}

    func requestAuthorizationIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            do {
                return try await center.requestAuthorization(options: [.alert, .sound, .badge])
            } catch {
                return false
            }
        }
        return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    func reschedule(reminders: [Reminder]) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        let enabled = reminders.filter { $0.enabled && $0.notify }
        // cap at 64
        let sorted = enabled.compactMap { r -> (Reminder, Date)? in
            guard let due = r.nextDue() else { return nil }
            return (r, due)
        }.sorted { $0.1 < $1.1 }.prefix(64)

        let quietStart = AppSettings.shared.remindersQuietStart
        let quietEnd = AppSettings.shared.remindersQuietEnd
        for (r, due) in sorted {
            var fireDate = due
            let hour = Calendar.current.component(.hour, from: due)
            // if within quiet hours, move to quiet end
            if quietStart > quietEnd {
                // spans midnight
                if hour >= quietStart || hour < quietEnd {
                    var comps = Calendar.current.dateComponents([.year,.month,.day], from: due)
                    comps.hour = quietEnd
                    comps.minute = 0
                    fireDate = Calendar.current.date(from: comps) ?? due
                    if fireDate <= due { fireDate = Calendar.current.date(byAdding: .day, value: 1, to: fireDate)! }
                }
            } else {
                if hour >= quietStart && hour < quietEnd {
                    var comps = Calendar.current.dateComponents([.year,.month,.day], from: due)
                    comps.hour = quietEnd
                    comps.minute = 0
                    fireDate = Calendar.current.date(from: comps) ?? due
                }
            }
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.scheduleSummary
            content.sound = .default
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let req = UNNotificationRequest(identifier: r.id, content: content, trigger: trigger)
            center.add(req)
        }
    }

    func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}

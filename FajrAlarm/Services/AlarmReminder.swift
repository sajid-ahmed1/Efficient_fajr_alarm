import Foundation
import UserNotifications

/// watchOS only lets the app set the next alarm while it's on screen. If you
/// get up without looking at the watch, these remind you to open the app.
enum AlarmReminder {
    private static let nowID = "set-next-now"
    private static let eveningID = "set-next-evening"
    private static var center: UNUserNotificationCenter { .current() }

    /// An alarm is set. Replaces earlier reminders with one for the evening
    /// after it, which is replaced again when the app is opened before then.
    static func alarmSet(_ plan: AlarmPlan) {
        center.removePendingNotificationRequests(withIdentifiers: [nowID])
        center.removeDeliveredNotifications(withIdentifiers: [nowID, eveningID])
        guard let evening = Calendar.current.nextDate(after: plan.sunrise, matching: DateComponents(hour: 20),
                                                      matchingPolicy: .nextTime) else { return }
        add(eveningID, title: "Tonight's alarm isn't set", at: evening.timeIntervalSinceNow)
    }

    /// An alarm ended while the app wasn't on screen.
    static func alarmEnded() {
        add(nowID, title: "Alarm off", at: 3)
    }

    static func clear() {
        center.removePendingNotificationRequests(withIdentifiers: [nowID, eveningID])
        center.removeDeliveredNotifications(withIdentifiers: [nowID, eveningID])
    }

    private static func add(_ id: String, title: String, at seconds: TimeInterval) {
        guard seconds > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = "Open Rise for Fajr to set your next alarm."
        content.sound = .default
        center.add(UNNotificationRequest(identifier: id, content: content,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)))
    }
}

import Foundation
import UserNotifications

/// Watch notifications for the Fajr after a Tahajjud night. They're set in
/// advance, so they still arrive if the Fajr alarm couldn't be scheduled
/// after Tahajjud. Cleared as soon as the real Fajr alarm rings.
enum FajrBackup {
    private static let ids = (0..<5).map { "fajr-backup-\($0)" }

    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    static func update(settings: AppSettings) {
        guard let plan = AlarmPlan.fajrAlarmsNeedingBackup(days: 3, settings: settings).first else {
            clear()
            return
        }
        let center = UNUserNotificationCenter.current()
        for (i, id) in ids.enumerated() {
            // One a minute from just after the latest wake-up time.
            let date = plan.deadline.addingTimeInterval(TimeInterval(60 * (i + 1)))
            let content = UNMutableNotificationContent()
            content.title = "Time for Fajr"
            content.body = "Sunrise is at \(plan.sunrise.formatted(date: .omitted, time: .shortened))."
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            // Adding the same identifier again replaces the old one.
            center.add(UNNotificationRequest(identifier: id, content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    static func clear() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }
}

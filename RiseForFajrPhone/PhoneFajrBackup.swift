import AlarmKit
import SwiftUI
import UserNotifications

/// A Fajr alarm on the iPhone for mornings after Tahajjud, in case the watch
/// couldn't schedule its second alarm. Set days ahead, and cancelled for a
/// morning once the watch says its alarm is off.
///
/// iOS 26 and later use a real alarm, which rings through Silent Mode and
/// Focus. Earlier versions fall back to notifications, which don't.
@MainActor
final class PhoneFajrBackup: ObservableObject {
    static let shared = PhoneFajrBackup()

    /// Alarms or notifications were refused, so the backup can't ring.
    @Published private(set) var isDenied = false

    private static let days = 8
    private static let doneKey = "fajrBackupDoneUntil"
    private static let alarmsKey = "fajrBackupAlarmIDs"
    private static let notificationPrefix = "fajr-backup-"
    private var work: Task<Void, Never>?

    /// Asks for permission, then sets the alarms.
    func requestPermission() async {
        if #available(iOS 26.0, *) {
            _ = try? await AlarmManager.shared.requestAuthorization()
        } else {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        }
        refresh()
    }

    /// The Fajr alarm that ends at `sunrise` was handled on the watch.
    func markDone(sunrise: Date) {
        UserDefaults.standard.set(sunrise, forKey: Self.doneKey)
        refresh()
    }

    /// Replaces every backup with the current settings' times. Runs one at a
    /// time, in order.
    func refresh() {
        let settings = AppSettings.shared
        let doneUntil = UserDefaults.standard.object(forKey: Self.doneKey) as? Date ?? .distantPast
        // Looks back an hour so a backup still due this morning isn't lost
        // once its wake window has begun.
        let dates = settings.setUpOnPhone && settings.tahajjud.phoneBackup
            ? AlarmPlan.fajrAlarmsNeedingBackup(after: Date().addingTimeInterval(-3600), days: Self.days, settings: settings)
                .filter { $0.sunrise > doneUntil.addingTimeInterval(60) && $0.backupTime > Date().addingTimeInterval(5) }
                .map(\.backupTime)
            : []
        let previous = work
        work = Task {
            await previous?.value
            if #available(iOS 26.0, *) {
                await setAlarms(dates)
            } else {
                await setNotifications(dates)
            }
        }
    }

    // MARK: iOS 26 and later

    @available(iOS 26.0, *)
    private struct Metadata: AlarmMetadata {}

    @available(iOS 26.0, *)
    private func setAlarms(_ dates: [Date]) async {
        let manager = AlarmManager.shared
        isDenied = manager.authorizationState == .denied
        let defaults = UserDefaults.standard
        for id in (defaults.stringArray(forKey: Self.alarmsKey) ?? []).compactMap(UUID.init) {
            try? manager.cancel(id: id)
        }
        defaults.removeObject(forKey: Self.alarmsKey)
        guard manager.authorizationState == .authorized else { return }

        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: "Time for Fajr")
        } else {
            alert = AlarmPresentation.Alert(title: "Time for Fajr",
                                            stopButton: AlarmButton(text: "Stop", textColor: .white,
                                                                    systemImageName: "stop.fill"))
        }
        let attributes = AlarmAttributes<Metadata>(presentation: AlarmPresentation(alert: alert),
                                                   tintColor: Theme.coral)
        for date in dates {
            let id = UUID()
            // Saved first, so an alarm can always be found and cancelled.
            defaults.set((defaults.stringArray(forKey: Self.alarmsKey) ?? []) + [id.uuidString],
                         forKey: Self.alarmsKey)
            _ = try? await manager.schedule(id: id, configuration: .alarm(schedule: .fixed(date), attributes: attributes))
        }
    }

    // MARK: Before iOS 26

    private func setNotifications(_ dates: [Date]) async {
        let center = UNUserNotificationCenter.current()
        isDenied = await center.notificationSettings().authorizationStatus == .denied
        let old = await center.pendingNotificationRequests().map(\.identifier)
            .filter { $0.hasPrefix(Self.notificationPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for (day, date) in dates.enumerated() {
            for minute in 0..<3 {
                let content = UNMutableNotificationContent()
                content.title = "Time for Fajr"
                content.body = "Your watch may not have woken you."
                content.sound = .default
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second],
                                                            from: date.addingTimeInterval(TimeInterval(minute * 60)))
                try? await center.add(UNNotificationRequest(
                    identifier: "\(Self.notificationPrefix)\(day)-\(minute)", content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            }
        }
    }
}

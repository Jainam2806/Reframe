import CameraFeature
import Foundation
import UserNotifications

/// Keeps the reminder with the system, on this phone. Nothing is sent from anywhere.
struct EndNotice: ReminderGiver {
    private static let name = "end"

    func plan(_ reminder: Reminder?) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.name])
        // One that came before the app was renewed is wrong now.
        center.removeDeliveredNotifications(withIdentifiers: [Self.name])
        guard let reminder else { return }
        // Without a question, messages may wait in Notification Center. Nobody has to decide anything at the start.
        guard (try? await center.requestAuthorization(options: [.alert, .sound, .provisional])) == true else { return }
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.detail
        content.sound = .default
        let day = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: day, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: Self.name, content: content, trigger: trigger))
    }

    func loudness() async -> ReminderLoudness {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined, .provisional: .quiet
        case .denied: .off
        default: .seen
        }
    }

    func askToBeSeen() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }
}

import Foundation
import UserNotifications

/// The "Still awake?" notification sent a few minutes after the wake-up check.
enum StillAwakeNotifier {
    static let category = "STILL_AWAKE"
    static let confirmAction = "CONFIRM_AWAKE"

    private static var center: UNUserNotificationCenter { .current() }

    static func identifier(for id: UUID) -> String { "still-awake-\(id.uuidString)" }

    static func requestAuthorization() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    static func registerCategory() {
        let action = UNNotificationAction(identifier: confirmAction, title: "I'm awake", options: [])
        let category = UNNotificationCategory(identifier: category, actions: [action],
                                              intentIdentifiers: [], options: [])
        center.setNotificationCategories([category])
    }

    static func schedule(alarmID: UUID, label: String, at date: Date, windowMinutes: Int) async {
        let content = UNMutableNotificationContent()
        content.title = "Still awake?"
        content.body = "Tap within \(windowMinutes) min or \(label) rings again."
        content.sound = .default
        content.categoryIdentifier = category
        content.interruptionLevel = .timeSensitive
        content.userInfo = ["alarmID": alarmID.uuidString]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        let request = UNNotificationRequest(identifier: identifier(for: alarmID), content: content, trigger: trigger)
        try? await center.add(request)
    }

    static func cancel(alarmID: UUID) {
        let ids = [identifier(for: alarmID)]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}

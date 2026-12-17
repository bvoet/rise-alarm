import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        StillAwakeNotifier.registerCategory()
        return true
    }

    /// Show the "Still awake?" notification even while Rise is open.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    /// Tapping the notification, or its "I'm awake" button, confirms you're awake.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let text = info["alarmID"] as? String, let id = UUID(uuidString: text) else { return }
        let action = response.actionIdentifier
        guard action == StillAwakeNotifier.confirmAction || action == UNNotificationDefaultActionIdentifier else { return }
        await MainActor.run { RingCoordinator.confirmAwake(alarmID: id) }
    }
}

import SwiftUI
import UserNotifications

@main
struct TandemApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static let timerCategory = "M0_TIMER"
    static let incrementAction = "M0_INCREMENT"

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: Self.timerCategory,
                actions: [
                    UNNotificationAction(identifier: Self.incrementAction, title: "Increment counter")
                ],
                intentIdentifiers: [],
                options: []
            )
        ])
        return true
    }

    // Notification action tapped (app backgrounded/closed): increments the shared counter.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == Self.incrementAction else { return }
        _ = try? CounterStore().increment()
    }

    // Show banners while the app is in the foreground too.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

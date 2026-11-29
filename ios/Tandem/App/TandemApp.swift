import SwiftUI
import UserNotifications

@main
struct TandemApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var moneyStore = MoneyStore(repository: MoneyRepository.makeDefault())
    @State private var planStore = PlanStore(repo: PlanRepository.makeDefault())
    @State private var focusStore = FocusStore(repo: FocusRepository.makeDefault())
    @State private var trainStore = TrainStore(repo: TrainRepository.makeDefault())
    @State private var measureStore = MeasureStore()
    @State private var toastBus = ToastBus()
    @State private var navBus = NavBus()
    @AppStorage("td_theme") private var theme = "system"

    init() {
        SyncEngine.shared.start()
        TDCalSync.shared.scanIfAuthorized()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(moneyStore)
                .environment(planStore)
                .environment(focusStore)
                .environment(trainStore)
                .environment(measureStore)
                .environment(toastBus)
                .environment(navBus)
                .environment(SyncEngine.shared)
                .environment(TDCalSync.shared)
                .preferredColorScheme(theme == "dark" ? .dark : theme == "light" ? .light : nil)
        }
    }
}

/// Notification plumbing kept minimal — bill/reminder scheduling lands with its module.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    // Show banners while the app is in the foreground too.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

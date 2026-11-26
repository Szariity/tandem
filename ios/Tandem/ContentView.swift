import ActivityKit
import SwiftUI
import UserNotifications

/// M0 spike screen — proves: App Group GRDB store, widget share, Live Activity,
/// notification with action. Not product UI.
struct ContentView: View {
    @State private var counter = 0
    @State private var groupAvailable = false
    @State private var status = "Idle"
    private let store = try? CounterStore()

    var body: some View {
        NavigationStack {
            List {
                Section("App Group database") {
                    LabeledContent("Container") {
                        Text(groupAvailable ? "available" : "MISSING")
                            .foregroundStyle(groupAvailable ? .green : .red)
                    }
                    LabeledContent("Granted groups") {
                        Text(ProvisioningInfo.grantedAppGroups.isEmpty
                             ? "none in profile"
                             : ProvisioningInfo.grantedAppGroups.joined(separator: "\n"))
                            .font(.footnote).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Active group") {
                        Text(AppGroup.activeGroupID ?? "none").font(.footnote)
                    }
                    LabeledContent("Counter") {
                        Text("\(counter)").font(.system(.title2, design: .rounded)).bold()
                    }
                    Button("Increment in app") {
                        if let store, let v = try? store.increment() { counter = v }
                    }
                    Button("Refresh") { reload() }
                }
                Section("Live Activity + notification") {
                    Button("Start test timer (2 min)") { startTimer() }
                    Text("Starts a Dynamic Island / lock-screen countdown and schedules a local notification with an Increment action at zero.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Status") { Text(status).font(.footnote) }
            }
            .navigationTitle("Tandem · M0")
        }
        .onAppear { reload() }
    }

    private func reload() {
        groupAvailable = AppGroup.containerURL != nil
        if let store, let v = try? store.value() { counter = v }
    }

    private func startTimer() {
        let end = Date().addingTimeInterval(120)
        if ActivityAuthorizationInfo().areActivitiesEnabled {
            do {
                let attrs = TimerActivityAttributes()
                let state = TimerActivityAttributes.ContentState(endDate: end)
                _ = try Activity<TimerActivityAttributes>.request(
                    attributes: attrs,
                    content: ActivityContent(state: state, staleDate: end)
                )
                status = "Live Activity running until \(end.formatted(date: .omitted, time: .shortened))"
            } catch {
                status = "Activity error: \(error.localizedDescription)"
            }
        } else {
            status = "Live Activities are disabled"
        }

        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "M0 timer done"
            content.body = "Use the Increment action — app can stay closed."
            content.categoryIdentifier = AppDelegate.timerCategory
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: "m0-timer",
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 120, repeats: false)
            )
            UNUserNotificationCenter.current().add(request)
        }
    }
}

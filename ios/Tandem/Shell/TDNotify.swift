import Foundation
import UserNotifications
import TandemCore

/// Local notification planner — workout start reminders + task due reminders.
/// Called on app foreground; schedules the next 7 days out, replacing prior schedules.
enum TDNotify {
    static func requestAuth() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func reschedule(plan: PlanStore, train: TrainStore) {
        let c = UNUserNotificationCenter.current()
        c.removeAllPendingNotificationRequests()
        var reqs: [UNNotificationRequest] = []

        // workout reminders — each program day at its start time, next 7 days
        let today = TLocalDate.today()
        for offset in 0..<7 {
            let d = today.addDays(offset)
            let wd = d.weekdayMon()
            guard let pd = train.programDays.first(where: { $0.weekday == wd && $0.templateID != nil }),
                  let tid = pd.templateID,
                  let name = train.templates.first(where: { $0.id == tid })?.name,
                  let time = pd.startTime else { continue }
            var comps = Calendar.current.dateComponents([.year, .month, .day], from: d.toDate())
            let parts = time.split(separator: ":").compactMap { Int($0) }
            comps.hour = parts.first ?? 6; comps.minute = parts.count > 1 ? parts[1] : 30
            guard comps.date != nil, comps.date! > Date() else { continue }
            let n = UNMutableNotificationContent()
            n.title = name
            n.body = "Time to train — ~25 min. Tap to open Tandem."
            n.sound = .default
            reqs.append(UNNotificationRequest(identifier: "workout-\(d.iso)",
                                              content: n, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }

        // task reminders — items due today/tomorrow at 09:00 (or their reminder offset)
        for item in plan.items where item.status == "open" && item.kind == .task {
            guard let due = item.dueDate else { continue }
            let delta = due.toDate().timeIntervalSince(today.toDate()) / 86400
            guard delta >= 0 && delta <= 2 else { continue }
            var comps = Calendar.current.dateComponents([.year, .month, .day], from: due.toDate())
            let offsetMin = item.reminderOffsetMin ?? 540 // default 09:00
            comps.hour = min(23, max(0, offsetMin / 60)); comps.minute = offsetMin % 60
            guard let fire = comps.date, fire > Date() else { continue }
            let n = UNMutableNotificationContent()
            n.title = item.title
            n.body = "Due \(due == today ? "today" : due.shortLabel())"
            n.sound = .default
            reqs.append(UNNotificationRequest(identifier: "task-\(item.id)",
                                              content: n, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
        reqs.forEach { c.add($0) }
    }
}

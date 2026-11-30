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

        // task reminders — untimed tasks anchor at 09:00 on the due day and the
        // offset is minutes BEFORE that ("a day before" → 09:00 yesterday).
        for item in plan.items where item.status == "open" && item.kind == .task {
            guard let due = item.dueDate else { continue }
            let delta = due.toDate().timeIntervalSince(today.toDate()) / 86400
            guard delta >= 0 && delta <= 2 else { continue }
            let fireDate = Calendar.current.date(
                byAdding: .minute, value: -(item.reminderOffsetMin ?? 0),
                to: Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: due.toDate()) ?? due.toDate())
            guard let f = fireDate, f > Date() else { continue }
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: f)
            let n = UNMutableNotificationContent()
            n.title = item.title
            n.body = "Due \(due == today ? "today" : due.shortLabel())"
            n.sound = .default
            reqs.append(UNNotificationRequest(identifier: "task-\(item.id)",
                                              content: n, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }

        // timed items with an explicit reminder — "remind me 30 min before"
        // fires at start - offset. Recurring items expand over the next 3 days.
        for item in plan.items where item.status == "open" && item.kind != .task {
            guard let off = item.reminderOffsetMin, let st = item.startTime,
                  let anchor = TDTime.minutes(st) else { continue }
            var dates: [TLocalDate] = []
            if let d = item.scheduledDate { dates.append(d) }
            if let r = item.rrule, let s = item.seriesStart {
                for o in 1..<3 where TDRecurrence.occursOn(rrule: r, seriesStart: s, date: today.addDays(o)) {
                    dates.append(today.addDays(o))
                }
            }
            for d in dates {
                let day0 = Calendar.current.startOfDay(for: d.toDate())
                guard let f = Calendar.current.date(byAdding: .minute, value: anchor - off, to: day0),
                      f > Date() else { continue }
                let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: f)
                let n = UNMutableNotificationContent()
                n.title = item.title
                n.body = off == 0 ? "Starting now" : "Starts at \(st) — in \(off) min"
                n.sound = .default
                reqs.append(UNNotificationRequest(identifier: "item-\(item.id)-\(d.iso)",
                                                  content: n, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            }
        }
        reqs.forEach { c.add($0) }
    }
}

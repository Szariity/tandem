import Foundation

/// Planner domain — items share one table with `kind` (04-planner §1.6, §9.1).
public enum TDItemKind: String, Equatable, Codable { case task, event, block }

public struct TDItem: Equatable, Identifiable {
    public var id: String
    public var kind: TDItemKind
    public var title: String
    public var notes: String
    public var projectID: String?
    public var important: Bool
    public var urgentOverride: Bool?
    public var delegatedTo: String?
    public var dueDate: TLocalDate?
    public var scheduledDate: TLocalDate?
    public var startTime: String?          // "HH:mm"
    public var durationMin: Int?
    public var estimateMin: Int?
    public var allDay: Bool
    public var endDate: TLocalDate?
    public var location: String?
    public var color: String?
    public var reminderOffsetMin: Int?
    public var rrule: String?
    public var seriesStart: TLocalDate?
    public var seriesID: String?
    /// Set on occurrence rows spawned by completing a recurring item — the
    /// parent keeps its rrule; the child freezes one date's done/skip state.
    public var occurrenceDate: TLocalDate?
    public var focusProjectID: String?
    public var focusTaskID: String?
    public var status: String              // open | done | skipped
    public var sortOrder: Double
    public var source: String

    public init(id: String, kind: TDItemKind = .task, title: String, notes: String = "",
                projectID: String? = nil, important: Bool = false, urgentOverride: Bool? = nil,
                delegatedTo: String? = nil, dueDate: TLocalDate? = nil,
                scheduledDate: TLocalDate? = nil, startTime: String? = nil,
                durationMin: Int? = nil, estimateMin: Int? = nil, allDay: Bool = false,
                endDate: TLocalDate? = nil, location: String? = nil, color: String? = nil,
                reminderOffsetMin: Int? = nil,
                rrule: String? = nil, seriesStart: TLocalDate? = nil, seriesID: String? = nil,
                occurrenceDate: TLocalDate? = nil,
                focusProjectID: String? = nil, focusTaskID: String? = nil,
                status: String = "open", sortOrder: Double = 0, source: String = "manual") {
        self.id = id; self.kind = kind; self.title = title; self.notes = notes
        self.projectID = projectID; self.important = important; self.urgentOverride = urgentOverride
        self.delegatedTo = delegatedTo; self.dueDate = dueDate; self.scheduledDate = scheduledDate
        self.startTime = startTime; self.durationMin = durationMin; self.estimateMin = estimateMin
        self.allDay = allDay; self.endDate = endDate; self.location = location; self.color = color
        self.reminderOffsetMin = reminderOffsetMin; self.rrule = rrule
        self.seriesStart = seriesStart; self.seriesID = seriesID
        self.occurrenceDate = occurrenceDate
        self.focusProjectID = focusProjectID; self.focusTaskID = focusTaskID
        self.status = status; self.sortOrder = sortOrder; self.source = source
    }

    /// No dates at all → Inbox (PLN-1.12).
    public var isInbox: Bool { kind == .task && dueDate == nil && scheduledDate == nil }
}

public struct TDProject: Equatable, Identifiable {
    public var id: String
    public var name: String
    public var color: String
    public var icon: String
    public var defaultImportant: Bool
    public var sortOrder: Double

    public init(id: String, name: String, color: String, icon: String = "folder.fill",
                defaultImportant: Bool = false, sortOrder: Double = 0) {
        self.id = id; self.name = name; self.color = color; self.icon = icon
        self.defaultImportant = defaultImportant; self.sortOrder = sortOrder
    }
}

// MARK: - Quadrant (04-planner §3.2 — deterministic)

public enum TDDQuadrant: Int, Equatable, Codable { case q1 = 1, q2, q3, q4 }

public enum PlannerCalc {
    public static func urgent(_ item: TDItem, today: TLocalDate, urgentWindowDays: Int = 2) -> Bool {
        if let o = item.urgentOverride { return o }
        // earliest of due/scheduled ≤ today + window → urgent
        var earliest: TLocalDate? = nil
        for d in [item.dueDate, item.scheduledDate].compactMap({ $0 }) {
            if earliest == nil || d < earliest! { earliest = d }
        }
        guard let e = earliest else { return false }
        return e <= today.addDays(urgentWindowDays)
    }

    public static func quadrant(_ item: TDItem, today: TLocalDate, urgentWindowDays: Int = 2) -> TDDQuadrant {
        let u = urgent(item, today: today, urgentWindowDays: urgentWindowDays)
        switch (item.important, u) {
        case (true, true): return .q1
        case (true, false): return .q2
        case (false, true): return .q3
        case (false, false): return .q4
        }
    }

    /// §3.4: quadrant → start-time today (earlier first) → due (earlier, none last) → sort_order.
    public static func taskOrder(today: TLocalDate, urgentWindowDays: Int = 2) -> (TDItem, TDItem) -> Bool {
        { a, b in
            let qa = quadrant(a, today: today, urgentWindowDays: urgentWindowDays).rawValue
            let qb = quadrant(b, today: today, urgentWindowDays: urgentWindowDays).rawValue
            if qa != qb { return qa < qb }
            let sa = a.scheduledDate == today ? (a.startTime ?? "99") : "99"
            let sb = b.scheduledDate == today ? (b.startTime ?? "99") : "99"
            if sa != sb { return sa < sb }
            if a.dueDate != b.dueDate {
                guard let da = a.dueDate else { return false }
                guard let db = b.dueDate else { return true }
                return da < db
            }
            return a.sortOrder < b.sortOrder
        }
    }
}

extension TLocalDate {
    /// Date arithmetic on calendar days.
    public func addDays(_ n: Int, calendar: Calendar = .current) -> TLocalDate {
        let d = calendar.date(byAdding: .day, value: n, to: toDate(calendar: calendar)) ?? toDate(calendar: calendar)
        return TLocalDate(d, calendar: calendar)
    }

    /// Weekday as 1=Mon … 7=Sun (matches program_day.weekday).
    public func weekdayMon(calendar: Calendar = .current) -> Int {
        (weekday(calendar: calendar) + 5) % 7 + 1
    }

    /// Localized weekday name ("Mon" / "Monday").
    public func weekdayLabel(short: Bool = false, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.dateFormat = short ? "EEE" : "EEEE"
        return f.string(from: toDate(calendar: calendar))
    }
}

// MARK: - Minimal recurrence (FREQ=DAILY|WEEKLY+BYDAY|MONTHLY — enough for seeds & common rules)

public enum TDRecurrence {
    /// Does an item with `rrule` (and `seriesStart`) occur on `date`?
    /// Supports: FREQ=DAILY|WEEKLY|MONTHLY|YEARLY, BYDAY=MO,TU,…, INTERVAL=N
    /// ("every 2 weeks", "every 3 months").
    public static func occursOn(rrule: String?, seriesStart: TLocalDate?, date: TLocalDate) -> Bool {
        guard let rule = rrule, let start = seriesStart else { return false }
        guard date >= start else { return false }
        let params = rule.split(separator: ";").reduce(into: [String: String]()) { dict, p in
            let kv = p.split(separator: "=")
            if kv.count == 2 { dict[String(kv[0])] = String(kv[1]) }
        }
        let interval = max(1, Int(params["INTERVAL"] ?? "1") ?? 1)
        switch params["FREQ"] {
        case "DAILY":
            return daysBetween(start, date) % interval == 0
        case "WEEKLY":
            if daysBetween(start, date) / 7 % interval != 0 { return false }
            if let byday = params["BYDAY"] {
                let days = byday.split(separator: ",").map { dayCode($0.trimmingCharacters(in: .whitespaces)) }
                return days.contains(date.weekdayMon())
            }
            return date.weekdayMon() == start.weekdayMon()
        case "MONTHLY":
            let mDelta = (date.year - start.year) * 12 + date.month - start.month
            guard mDelta % interval == 0 else { return false }
            return date.day == start.day || (date.day == date.yearMonth.daysInMonth() && start.day > date.yearMonth.daysInMonth())
        case "YEARLY":
            return date.month == start.month && date.day == start.day
        default: return false
        }
    }

    /// Calendar-day difference between two local dates (date - start).
    private static func daysBetween(_ start: TLocalDate, _ date: TLocalDate) -> Int {
        let cal = Calendar.current
        let s = cal.startOfDay(for: start.toDate(calendar: cal))
        let e = cal.startOfDay(for: date.toDate(calendar: cal))
        return cal.dateComponents([.day], from: s, to: e).day ?? 0
    }

    private static func dayCode(_ s: String) -> Int {
        switch s.uppercased() {
        case "MO": return 1
        case "TU": return 2
        case "WE": return 3
        case "TH": return 4
        case "FR": return 5
        case "SA": return 6
        case "SU": return 7
        default: return 0
        }
    }
}

import Foundation

/// A calendar day with no time component — what every Tandem date is stored as.
public struct TLocalDate: Equatable, Comparable, Hashable, Codable {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// Parse "YYYY-MM-DD" (the stored format). Nil on malformed input.
    public init?(iso: String) {
        let parts = iso.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), (1...31).contains(d) else { return nil }
        self.init(year: y, month: m, day: d)
    }

    public static func < (a: TLocalDate, b: TLocalDate) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    public var iso: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public var yearMonth: TYearMonth { TYearMonth(year: year, month: month) }

    public func toDate(calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date.distantPast
    }

    public static func today(calendar: Calendar = .current) -> TLocalDate {
        TLocalDate(Date(), calendar: calendar)
    }

    /// "Wed 25", "Mon 1 Dec"
    public func shortLabel(calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.dateFormat = "EEE d MMM"
        return f.string(from: toDate(calendar: calendar))
    }

    public func weekday(calendar: Calendar = .current) -> Int {
        calendar.component(.weekday, from: toDate(calendar: calendar))
    }
}

/// A calendar month ("2026-11"), opaque period key for budgets.
public struct TYearMonth: Equatable, Comparable, Hashable, Codable {
    public var year: Int
    public var month: Int

    public init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    public static func < (a: TYearMonth, b: TYearMonth) -> Bool {
        (a.year, a.month) < (b.year, b.month)
    }

    public var periodKey: String {
        String(format: "%04d-%02d", year, month)
    }

    /// "November 2026"
    public var label: String {
        let f = DateFormatter()
        f.dateFormat = "MMMM yyyy"
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = 1
        let d = Calendar.current.date(from: comps) ?? Date.distantPast
        return f.string(from: d)
    }

    public static func current(calendar: Calendar = .current) -> TYearMonth {
        let c = calendar.dateComponents([.year, .month], from: Date())
        return TYearMonth(year: c.year ?? 1970, month: c.month ?? 1)
    }

    public func adding(months n: Int) -> TYearMonth {
        var y = year
        var m = month + n
        while m > 12 { m -= 12; y += 1 }
        while m < 1 { m += 12; y -= 1 }
        return TYearMonth(year: y, month: m)
    }

    public var previous: TYearMonth { adding(months: -1) }
    public var next: TYearMonth { adding(months: 1) }

    public func daysInMonth(calendar: Calendar = .current) -> Int {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        let d = calendar.date(from: comps) ?? Date.distantPast
        return calendar.range(of: .day, in: .month, for: d)?.count ?? 30
    }

    /// Weekday (1=Mon…7=Sun) of the 1st, for Monday-start grids.
    public func firstWeekdayMondayStart(calendar: Calendar = .current) -> Int {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = 1
        let d = calendar.date(from: comps) ?? Date.distantPast
        let wd = calendar.component(.weekday, from: d) // 1=Sun…7=Sat
        return (wd + 5) % 7 + 1
    }
}

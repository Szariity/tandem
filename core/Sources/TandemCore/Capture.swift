import Foundation

/// Quick-add capture — what the text turned into (capture.html mockup).
public enum TDCaptureKind: String, CaseIterable {
    case auto, task, event, expense, income, transfer, block
    public var label: String { rawValue.capitalized }
}

public struct TDCaptureParse: Equatable {
    public var kind: TDCaptureKind = .task   // resolved — never .auto
    public var title = ""
    public var date: TLocalDate? = nil
    public var minutes: Int? = nil           // time of day, minutes since midnight
    public var amountMinor: Int64? = nil
    public var isIncome = false

    public var timeString: String? {
        guard let m = minutes else { return nil }
        return String(format: "%02d:%02d", m / 60, m % 60)
    }
}

/// Pulls dates, times and amounts out of free text:
/// "lunch with Steven friday 12:30" → Event, title "Lunch with Steven", Fri, 12:30.
/// "coffee R45 cash" → Expense, R45.00, payee-ish title "coffee cash".
public enum TDCapture {

    private static let days: [(String, Int)] = [
        ("mon", 1), ("tue", 2), ("wed", 3), ("thu", 4), ("fri", 5), ("sat", 6), ("sun", 7)]
    private static let timeWords: [(String, Int)] = [
        ("morning", 9 * 60), ("midday", 12 * 60), ("noon", 12 * 60),
        ("afternoon", 14 * 60), ("evening", 18 * 60), ("tonight", 19 * 60), ("night", 20 * 60)]
    private static let incomeWords = ["salary", "refund", "received", "deposit", "cashback", "paid me", "income"]
    private static let moneyWords = ["paid", "spent", "bought", "cash", "card", "cost"]

    /// `preferred` = the chip the user picked (.auto → guess from the text).
    public static func parse(_ raw: String, preferred: TDCaptureKind, today: TLocalDate) -> TDCaptureParse {
        var p = TDCaptureParse()
        var rest = " " + raw.trimmingCharacters(in: .whitespaces) + " "
        let lower = rest.lowercased()

        // amount — R-prefixed first, then +amount (income), then decimals, then bare ints
        if let m = match(#"R\s?(\d[\d ]*(?:[.,]\d{1,2})?)"#, in: rest) {
            p.amountMinor = parseAmount(m.group(1, in: rest)); rest = rest.removing(m.range)
        } else if let m = match(#"\+\s?(\d+(?:[.,]\d{1,2})?)"#, in: rest) {
            p.amountMinor = parseAmount(m.group(1, in: rest)); p.isIncome = true
            rest = rest.removing(m.range)
        } else if let m = match(#"\b(\d+(?:[.,]\d{2}))\b"#, in: rest) {
            p.amountMinor = parseAmount(m.group(1, in: rest)); rest = rest.removing(m.range)
        } else if (preferred == .expense || preferred == .income || moneyWords.contains(where: lower.contains)),
                  let m = match(#"\b(\d{1,6})\b"#, in: rest) {
            p.amountMinor = parseAmount(m.group(1, in: rest)); rest = rest.removing(m.range)
        }
        if incomeWords.contains(where: lower.contains) { p.isIncome = true }

        // date — explicit words first, then weekday names, then "in N days", then "the 15th"
        if let m = match(#"\b(tomorrow|tmrw|tmr)\b"#, in: rest) {
            p.date = today.addDays(1); rest = rest.removing(m.range)
        } else if let m = match(#"\b(yesterday)\b"#, in: rest) {
            p.date = today.addDays(-1); rest = rest.removing(m.range)
        } else if let m = match(#"\b(today|tonight)\b"#, in: rest) {
            p.date = today; rest = rest.removing(m.range)
        } else if let m = match(#"\b(next)\s+(mon|tue|wed|thu|fri|sat|sun)(day)?\b"#, in: rest) {
            let target = dayNumber(m.group(2, in: rest))
            p.date = today.addDays(deltaTo(target, from: today, forceNext: true))
            rest = rest.removing(m.range)
        } else if let m = match(#"\b(mon|tue|wed|thu|fri|sat|sun)(day)?\b"#, in: rest) {
            let target = dayNumber(m.group(1, in: rest))
            p.date = today.addDays(deltaTo(target, from: today, forceNext: false))
            rest = rest.removing(m.range)
        } else if let m = match(#"\bin\s+(\d{1,3})\s+days?\b"#, in: rest) {
            p.date = today.addDays(Int(m.group(1, in: rest)) ?? 0); rest = rest.removing(m.range)
        } else if let m = match(#"\bthe\s+(\d{1,2})(?:st|nd|rd|th)\b"#, in: rest) {
            if let d = Int(m.group(1, in: rest)) {
                var y = today.year, mo = today.month
                if d <= today.day { mo += 1; if mo > 12 { mo = 1; y += 1 } }
                p.date = TLocalDate(year: y, month: mo, day: min(d, TYearMonth(year: y, month: mo).daysInMonth()))
            }
            rest = rest.removing(m.range)
        }

        // time — "12:30"/"12h30"/"2pm" first, then day-part words
        if let m = match(#"\b(\d{1,2})\s*[:h\.]\s*(\d{2})\s*(am|pm)?\b"#, in: rest) {
            p.minutes = toMinutes(h: Int(m.group(1, in: rest)) ?? 0,
                                  m: Int(m.group(2, in: rest)) ?? 0,
                                  ampm: m.group(3, in: rest))
            rest = rest.removing(m.range)
        } else if let m = match(#"\b(\d{1,2})\s*(am|pm)\b"#, in: rest) {
            p.minutes = toMinutes(h: Int(m.group(1, in: rest)) ?? 0, m: 0, ampm: m.group(2, in: rest))
            rest = rest.removing(m.range)
        } else {
            for (w, mins) in timeWords where rest.lowercased().contains(w) {
                if let m = match("\\b\(w)\\b", in: rest) { rest = rest.removing(m.range) }
                p.minutes = p.minutes ?? mins
            }
        }

        // kind — explicit chip wins; otherwise amount→money, time→event, else task
        p.kind = preferred == .auto
            ? (p.amountMinor != nil ? (p.isIncome ? .income : .expense)
               : p.minutes != nil ? .event : .task)
            : preferred
        if p.kind == .income { p.isIncome = true }

        // title — whatever the parser didn't eat
        var t = rest.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        for _ in 0..<3 {
            if let m = match(#"^(with|for|at|on|to|from|the|a|an|of|in|my)\s+"#, in: t) {
                t = String(t[m.range.upperBound...])
            } else { break }
        }
        while let m = match(#"\s+(with|for|at|on|to|the|a|an|of|in)$"#, in: t) {
            t = String(t[..<m.range.lowerBound])
        }
        p.title = t.isEmpty ? "" : t.prefix(1).uppercased() + t.dropFirst()
        return p
    }

    // MARK: helpers

    private struct M { let range: Range<String.Index>; let match: NSTextCheckingResult
        func group(_ n: Int, in s: String) -> String {
            guard n < match.numberOfRanges, let r = Range(match.range(at: n), in: s) else { return "" }
            return String(s[r])
        }
    }

    private static func match(_ pattern: String, in s: String) -> M? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let r = Range(m.range, in: s) else { return nil }
        return M(range: r, match: m)
    }

    private static func parseAmount(_ s: String) -> Int64? {
        let cleaned = s.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")
        guard let v = Double(cleaned) else { return nil }
        return Int64((v * 100).rounded())
    }

    private static func dayNumber(_ abbr: String) -> Int {
        days.first(where: { abbr.lowercased().hasPrefix($0.0) })?.1 ?? 1
    }

    /// Mon=1…Sun=7. Plain weekday → the coming occurrence (same-day = today);
    /// "next X" → that weekday in the following week.
    private static func deltaTo(_ target: Int, from today: TLocalDate, forceNext: Bool) -> Int {
        let d = (target - today.weekdayMon() + 7) % 7
        return forceNext ? d + 7 : d
    }

    private static func toMinutes(h: Int, m: Int, ampm: String) -> Int {
        var h = h
        let ap = ampm.lowercased()
        if ap == "pm" && h < 12 { h += 12 }
        if ap == "am" && h == 12 { h = 0 }
        return min(23 * 60 + 59, max(0, h * 60 + m))
    }
}

private extension String {
    func removing(_ r: Range<String.Index>) -> String {
        replacingCharacters(in: r, with: " ")
    }
}

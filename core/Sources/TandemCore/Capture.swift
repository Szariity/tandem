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
    public var location: String? = nil
    /// Dated but untimed — "sammy's birthday on 13 december" → all-day event.
    public var allDay = false
    /// Duration in minutes — "1 to 3", "for 2 hours", "meeting 90min".
    public var durationMin: Int? = nil
    /// Reminder offset in minutes BEFORE the item's anchor time.
    public var reminderMin: Int? = nil
    /// Recurrence rule (iCal-lite: "FREQ=WEEKLY;BYDAY=MO").
    public var recur: String? = nil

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
    private static let months: [(String, Int)] = [
        ("jan", 1), ("feb", 2), ("mar", 3), ("apr", 4), ("may", 5), ("jun", 6),
        ("jul", 7), ("aug", 8), ("sep", 9), ("oct", 10), ("nov", 11), ("dec", 12)]
    /// Full names first so alternation prefers them; \b after keeps "maybe"/
    /// "march"→"marathon"-style bleed-outs from misfiring as months.
    private static let monthPat =
        #"(january|jan|february|feb|march|mar|april|apr|may|june|jun|july|jul|august|aug|september|sept|sep|october|oct|november|nov|december|dec)\b"#
    private static let timeWords: [(String, Int)] = [
        ("morning", 9 * 60), ("midday", 12 * 60), ("noon", 12 * 60),
        ("afternoon", 14 * 60), ("evening", 18 * 60), ("tonight", 19 * 60), ("night", 20 * 60)]
    private static let incomeWords = ["salary", "refund", "received", "deposit", "cashback", "paid me", "income"]
    private static let moneyWords = ["paid", "spent", "bought", "cash", "card", "cost", "rand", "bucks"]
    /// Things that are inherently all-day — birthday, anniversary, a holiday.
    private static let allDayWords = ["birthday", "anniversary", "holiday", "public holiday"]
    private static let numWords: [(String, Int)] = [
        ("one", 1), ("two", 2), ("three", 3), ("four", 4), ("five", 5), ("six", 6),
        ("seven", 7), ("eight", 8), ("nine", 9), ("ten", 10), ("eleven", 11), ("twelve", 12)]
    /// Verbs that make the right side of " and " its own item —
    /// "pay rent and buy milk" splits, "milk and bread" doesn't.
    private static let actionVerbs: Set<String> = [
        "buy", "pay", "call", "email", "text", "phone", "book", "pick", "drop",
        "get", "fetch", "collect", "renew", "cancel", "schedule", "arrange",
        "fix", "clean", "wash", "submit", "send", "transfer", "deposit",
        "withdraw", "do", "make", "take", "finish", "start", "return",
        "deliver", "order", "feed", "walk", "mow", "pack", "water", "post",
        "gym", "train", "lunch", "dinner", "meet", "fetch", "sort", "sign"]

    /// `preferred` = the chip the user picked (.auto → guess from the text).
    /// `nowMinutes` lets bare "at N" pick the next sensible o'clock; nil keeps tests deterministic.
    public static func parse(_ raw: String, preferred: TDCaptureKind, today: TLocalDate,
                             nowMinutes: Int? = nil) -> TDCaptureParse {
        var p = TDCaptureParse()
        var rest = " " + raw.trimmingCharacters(in: .whitespaces) + " "
        let lower = rest.lowercased()

        // amount — R-prefixed first, then +amount (income), then decimals, then bare ints.
        // The lookbehind stops case-insensitive 'r' inside words ("december 13" →
        // 'r' + " 13" was being eaten as a R13 amount).
        if let m = match(#"(?<![A-Za-z])R\s?(\d[\d ]*(?:[.,]\d{1,2})?)"#, in: rest) {
            p.amountMinor = parseAmount(m.group(1, in: rest)); rest = rest.removing(m.range)
        } else if let m = match(#"\+\s?(\d+(?:[.,]\d{1,2})?)"#, in: rest) {
            p.amountMinor = parseAmount(m.group(1, in: rest)); p.isIncome = true
            rest = rest.removing(m.range)
        } else if let m = match(#"\b(\d+(?:[.,]\d{2}))\b"#, in: rest) {
            p.amountMinor = parseAmount(m.group(1, in: rest)); rest = rest.removing(m.range)
        } else if (preferred == .expense || preferred == .income || hasWord(moneyWords, in: lower)),
                  let m = match(#"\b(\d{1,6})\b"#, in: rest) {
            p.amountMinor = parseAmount(m.group(1, in: rest)); rest = rest.removing(m.range)
        }
        if hasWord(incomeWords, in: lower) { p.isIncome = true }

        // recurrence — before the date chain so "every monday" feeds both
        // the anchor date AND the rule instead of leaving "every" in the title.
        if let m = match(#"\bevery\s+other\s+(day|week|month|fortnight)s?\b"#, in: rest) {
            let u = m.group(1, in: rest).lowercased()
            p.recur = u.hasPrefix("day") ? "FREQ=DAILY;INTERVAL=2"
                : u.hasPrefix("fortnight") || u.hasPrefix("week") ? "FREQ=WEEKLY;INTERVAL=2"
                : "FREQ=MONTHLY;INTERVAL=2"
            rest = rest.removing(m.range)
        } else if let m = match(#"\bevery\s+(\d+|one|two|three|four|five|six)\s+(day|week|month|year)s?\b"#, in: rest) {
            let n = hourOf(m.group(1, in: rest)) ?? 1
            let f: String = switch m.group(2, in: rest).lowercased() {
            case "day": "DAILY"; case "week": "WEEKLY"; case "month": "MONTHLY"; default: "YEARLY" }
            p.recur = "FREQ=\(f);INTERVAL=\(n)"
            rest = rest.removing(m.range)
        } else if let m = match(#"\bevery\s+(mon|tue|wed|thu|fri|sat|sun)(?:day)?s?\b"#, in: rest) {
            let target = dayNumber(m.group(1, in: rest))
            p.recur = "FREQ=WEEKLY;BYDAY=\(dayCode(target))"
            p.date = today.addDays(deltaTo(target, from: today, forceNext: false))
            rest = rest.removing(m.range)
        } else if let m = match(#"\b(daily|every\s+day)\b"#, in: rest) {
            p.recur = "FREQ=DAILY"; rest = rest.removing(m.range)
        } else if let m = match(#"\b(weekdays|every\s+weekday)\b"#, in: rest) {
            p.recur = "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR"; rest = rest.removing(m.range)
        } else if let m = match(#"\b(fortnightly|biweekly|every\s+second\s+week)\b"#, in: rest) {
            p.recur = "FREQ=WEEKLY;INTERVAL=2"; rest = rest.removing(m.range)
        } else if let m = match(#"\b(weekly|every\s+week)\b"#, in: rest) {
            p.recur = "FREQ=WEEKLY"; p.date = p.date ?? today; rest = rest.removing(m.range)
        } else if let m = match(#"\b(monthly|every\s+month)\b"#, in: rest) {
            p.recur = "FREQ=MONTHLY"; p.date = p.date ?? today; rest = rest.removing(m.range)
        } else if let m = match(#"\b(yearly|annually|every\s+year)\b"#, in: rest) {
            p.recur = "FREQ=YEARLY"; p.date = p.date ?? today; rest = rest.removing(m.range)
        }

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
        } else if let m = match(#"\b(last)\s+(mon|tue|wed|thu|fri|sat|sun)(day)?\b"#, in: rest) {
            // "lunch last friday" — the most recent past occurrence.
            let target = dayNumber(m.group(2, in: rest))
            var back = (today.weekdayMon() - target + 7) % 7
            if back == 0 { back = 7 }
            p.date = today.addDays(-back); rest = rest.removing(m.range)
        } else if let m = match(#"\b(mon|tue|wed|thu|fri|sat|sun)(day)?\b"#, in: rest) {
            let target = dayNumber(m.group(1, in: rest))
            p.date = today.addDays(deltaTo(target, from: today, forceNext: false))
            rest = rest.removing(m.range)
        } else if let m = match(#"\bin\s+(\d+|one|two|three|four|five|six)\s+weeks?\b"#, in: rest) {
            p.date = today.addDays(7 * (hourOf(m.group(1, in: rest)) ?? 1)); rest = rest.removing(m.range)
        } else if let m = match(#"\bin\s+(\d+|one|two|three)\s+months?\b"#, in: rest) {
            p.date = addMonths(today, hourOf(m.group(1, in: rest)) ?? 1); rest = rest.removing(m.range)
        } else if let m = match(#"\b(\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten)\s+days?\s+ago\b"#, in: rest) {
            p.date = today.addDays(-(hourOf(m.group(1, in: rest)) ?? 1)); rest = rest.removing(m.range)
        } else if let m = match(#"\bin\s+(\d{1,3})\s+days?\b"#, in: rest) {
            p.date = today.addDays(Int(m.group(1, in: rest)) ?? 0); rest = rest.removing(m.range)
        } else if let m = match(#"\bnext\s+week\b"#, in: rest) {
            // Start of next week (coming Monday +7 if today IS Monday).
            p.date = today.addDays(deltaTo(1, from: today, forceNext: true)); rest = rest.removing(m.range)
        } else if let m = match(#"\blast\s+week\b"#, in: rest) {
            p.date = today.addDays(-7); rest = rest.removing(m.range)
        } else if let m = match(#"\b(next)\s+weekend\b"#, in: rest) {
            // The weekend AFTER the coming one: from Mon–Fri it's +7 past this
            // Saturday; already IN a weekend → the following Saturday.
            let sat = deltaTo(6, from: today, forceNext: false)
            p.date = today.addDays(sat + 7)
            rest = rest.removing(m.range)
        } else if let m = match(#"\b(this\s+)?weekend\b"#, in: rest) {
            p.date = today.addDays(deltaTo(6, from: today, forceNext: false)); rest = rest.removing(m.range)
        } else if let m = match(#"\b(end\s+of\s+(the\s+)?month|eom)\b"#, in: rest) {
            let ym = TYearMonth(year: today.year, month: today.month)
            p.date = TLocalDate(year: today.year, month: today.month, day: ym.daysInMonth())
            rest = rest.removing(m.range)
        } else if let m = match(#"\b(\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?"# + monthPat
                               + #"(?:\s*,?\s*(\d{4}))?\b"#, in: rest) {
            // "13 December" / "13th of December" / "13 dec 2025" — before the bare
            // "the 15th" rule, or it'd eat the ordinal and leave "of December".
            p.date = monthDate(day: m.group(1, in: rest), monthWord: m.group(2, in: rest),
                               year: m.group(3, in: rest), today: today)
            rest = rest.removing(m.range)
        } else if let m = match(#"\b"# + monthPat
                               + #"\s+(\d{1,2})(?:st|nd|rd|th)?(?:\s*,?\s*(\d{4}))?\b"#, in: rest) {
            // "December 13" / "Dec 13th" / "December 13, 2025"
            p.date = monthDate(day: m.group(2, in: rest), monthWord: m.group(1, in: rest),
                               year: m.group(3, in: rest), today: today)
            rest = rest.removing(m.range)
        } else if let m = match(#"\bthe\s+(\d{1,2})(?:st|nd|rd|th)\b"#, in: rest) {
            if let d = Int(m.group(1, in: rest)) {
                var y = today.year, mo = today.month
                // Money context ("lunch R45 on the 20th" said on the 25th) is
                // logging a PAST spend → this month. Planning context → next.
                let moneyish = preferred == .expense || preferred == .income
                    || p.amountMinor != nil || hasWord(moneyWords, in: lower)
                if d <= today.day && !moneyish { mo += 1; if mo > 12 { mo = 1; y += 1 } }
                p.date = TLocalDate(year: y, month: mo, day: min(d, TYearMonth(year: y, month: mo).daysInMonth()))
            }
            rest = rest.removing(m.range)
        }

        // time range — "1 to 3", "1-3pm", "12:30-14:00" — sets start + duration.
        // Runs before single-time matching; am/pm on either end biases the other;
        // no am/pm at all → the same prefer-PM heuristic as "at N" (1–6 → PM).
        if let m = match(#"\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\s*(?:-|–|—|\bto\b|\buntil\b|\btill\b)\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\b"#, in: rest) {
            let h1 = Int(m.group(1, in: rest)) ?? 0, m1 = Int(m.group(2, in: rest)) ?? 0
            let h2 = Int(m.group(4, in: rest)) ?? 0, m2 = Int(m.group(5, in: rest)) ?? 0
            let ap1 = m.group(3, in: rest), ap2 = m.group(6, in: rest)
            var start = toMinutes(h: h1, m: m1, ampm: ap1)
            var end = toMinutes(h: h2, m: m2, ampm: ap2)
            if ap1.isEmpty && ap2.lowercased() == "pm" && h1 < 12 {
                start = toMinutes(h: h1, m: m1, ampm: "pm")   // "1 to 3pm" → 13:00–15:00
            } else if ap1.isEmpty && ap2.isEmpty && h1 <= 6 && h1 * 60 + m1 < 13 * 60 {
                start = toMinutes(h: h1, m: m1, ampm: "pm")   // "1 to 3" → 13:00–15:00
            }
            if ap2.isEmpty && end <= start { end += 12 * 60 } // "10 to 1" → 10:00–13:00
            else if end <= start { end += 12 * 60 }
            p.minutes = start; p.durationMin = end - start
            rest = rest.removing(m.range)
        } else if let m = match(#"\b(\d{1,2})\s*[:h\.]\s*(\d{2})\s*(am|pm)?\b"#, in: rest) {
            p.minutes = toMinutes(h: Int(m.group(1, in: rest)) ?? 0,
                                  m: Int(m.group(2, in: rest)) ?? 0,
                                  ampm: m.group(3, in: rest))
            rest = rest.removing(m.range)
        } else if let m = match(#"\b(\d{1,2})\s*(am|pm)\b"#, in: rest) {
            p.minutes = toMinutes(h: Int(m.group(1, in: rest)) ?? 0, m: 0, ampm: m.group(2, in: rest))
            rest = rest.removing(m.range)
        } else if let m = match(#"\bat\s+(\d{1,2}|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)\s*(?:o'?clock)?\b"#, in: rest),
                  let h = hourOf(m.group(1, in: rest)), h >= 1, h <= 24 {
            // "lunch at 1" / "meet at five" — voice transcripts rarely include am/pm
            let (mins, moved) = inferAtHour(h, now: nowMinutes, today: today)
            p.minutes = mins
            if p.date == nil { p.date = moved }
            rest = rest.removing(m.range)
        } else {
            for (w, mins) in timeWords where rest.lowercased().contains(w) {
                if let m = match("\\b\(w)\\b", in: rest) { rest = rest.removing(m.range) }
                p.minutes = p.minutes ?? mins
            }
        }

        // reminder — "remind me 30 minutes before" / "a day before" → minutes
        // BEFORE the anchor (start or 09:00). Runs before bare durations so it
        // keeps its quantity ("remind me 30 minutes before" isn't a 30-min duration).
        if let m = match(#"\bremind(?:er)?(?:\s+me)?(?:\s+(\d+|an?|one|two|three|four|five|six|seven|eight|nine|ten))?\s*(minutes?|mins?|hours?|hrs?|hr|days?|weeks?)?\s*(?:before|beforehand|earlier)?\b"#, in: rest) {
            let nS = m.group(1, in: rest)
            let n = nS.isEmpty ? 0 : (nS == "a" || nS == "an" ? 1 : hourOf(nS) ?? 0)
            let unit = m.group(2, in: rest).lowercased()
            let mult: Int = unit.hasPrefix("week") ? 10080 : unit.hasPrefix("day") ? 1440
                : unit.hasPrefix("h") ? 60 : 1
            p.reminderMin = nS.isEmpty ? 0 : n * mult
            rest = rest.removing(m.range)
        }

        // duration — "for 2 hours" / "for an hour" / "90min" / "1.5h".
        if p.durationMin == nil {
            if let m = match(#"\bfor\s+(an?\s+|half\s+an?\s+|(\d+(?:[.,]\d+)?)\s*|(one|two|three|four|five|six)\s+)(hours?|hrs?|h|minutes?|mins?|m)\b"#, in: rest) {
                let numS = m.group(1, in: rest).lowercased().trimmingCharacters(in: .whitespaces)
                let unit = m.group(4, in: rest).lowercased()
                let n: Double = numS.hasPrefix("a") || numS == "an" || numS.hasPrefix("half") ? (numS.hasPrefix("half") ? 0.5 : 1)
                    : (numWords.first { numS.hasPrefix($0.0) }?.1).map(Double.init) ?? Double(numS.replacingOccurrences(of: ",", with: ".")) ?? 0
                p.durationMin = Int((unit.hasPrefix("h") ? n * 60 : n).rounded())
                if p.durationMin == 0 { p.durationMin = nil } else { rest = rest.removing(m.range) }
            } else if let m = match(#"\b(\d+(?:[.,]\d+)?)\s*(hours?|hrs?|h|minutes?|mins?)\b"#, in: rest) {
                let n = Double(m.group(1, in: rest).replacingOccurrences(of: ",", with: ".")) ?? 0
                p.durationMin = Int((m.group(2, in: rest).lowercased().hasPrefix("h") ? n * 60 : n).rounded())
                rest = rest.removing(m.range)
            }
        }

        // location — a leftover trailing "at <place>" (the "at <time>" patterns
        // already ate theirs). "lunch at sam's coffee shop at 1" → place + 13:00.
        if let m = match(#"\bat\s+((?:the\s+)?[A-Za-z'&\-\.]+(?:\s+[A-Za-z'&\-\.]+){0,5})\s*$"#, in: rest) {
            let loc = m.group(1, in: rest).trimmingCharacters(in: .whitespaces)
            if !loc.isEmpty { p.location = loc; rest = rest.removing(m.range) }
        }

        // all-day — dated + untimed. In auto mode a keyword AND a date must both be
        // present ("buy birthday gift" has no date → stays a task); an explicit
        // Event chip with no clock time is all-day outright.
        if p.minutes == nil,
           (preferred == .event || (p.date != nil && hasWord(allDayWords, in: lower))) {
            p.allDay = true
        }

        // kind — explicit chip wins; otherwise amount→money, time→event,
        // all-day→event, else task
        p.kind = preferred == .auto
            ? (p.amountMinor != nil ? (p.isIncome ? .income : .expense)
               : p.minutes != nil ? .event
               : p.allDay ? .event : .task)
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

    /// Conservative multi-item split: "pay rent and buy milk" → 2 items, but
    /// "buy milk and bread and eggs" → 1 (right sides aren't independent actions).
    /// A segment starts a new item only if it leads with an action verb or
    /// carries its own date/time/amount.
    public static func split(_ raw: String) -> [String] {
        let segs = raw.components(separatedBy: " and ")
        guard segs.count > 1 else { return [raw] }
        var items = [segs[0]]
        for s in segs.dropFirst() {
            let word = s.split(separator: " ").first.map {
                $0.lowercased().trimmingCharacters(in: .punctuationCharacters) } ?? ""
            let standalone = parse(s, preferred: .auto, today: .today())
            if actionVerbs.contains(word) || standalone.date != nil
                || standalone.minutes != nil || standalone.amountMinor != nil {
                items.append(s)
            } else {
                items[items.count - 1] += " and " + s
            }
        }
        return items
    }

    // MARK: helpers

    private static func dayCode(_ wd: Int) -> String {
        ["MO", "TU", "WE", "TH", "FR", "SA", "SU"][max(1, min(7, wd)) - 1]
    }

    private static func addMonths(_ d: TLocalDate, _ n: Int) -> TLocalDate {
        var y = d.year, mo = d.month + n
        while mo > 12 { mo -= 12; y += 1 }
        return TLocalDate(year: y, month: mo,
                          day: min(d.day, TYearMonth(year: y, month: mo).daysInMonth()))
    }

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

    /// Whole-word check — substring matching would fire "rand" inside "grand".
    private static func hasWord(_ words: [String], in lower: String) -> Bool {
        words.contains {
            lower.range(of: "\\b\(NSRegularExpression.escapedPattern(for: $0))\\b",
                        options: .regularExpression) != nil
        }
    }

    private static func parseAmount(_ s: String) -> Int64? {
        let cleaned = s.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")
        guard let v = Double(cleaned) else { return nil }
        return Int64((v * 100).rounded())
    }

    private static func dayNumber(_ abbr: String) -> Int {
        days.first(where: { abbr.lowercased().hasPrefix($0.0) })?.1 ?? 1
    }

    /// "13 December" / "December 13" — no year → the next occurrence (so "dec 2"
    /// said in January lands this year, but "dec 2" said on Dec 30 means next year).
    private static func monthDate(day: String, monthWord: String, year: String,
                                  today: TLocalDate) -> TLocalDate? {
        guard let d = Int(day),
              let mo = months.first(where: { monthWord.lowercased().hasPrefix($0.0) })?.1
        else { return nil }
        func build(_ y: Int) -> TLocalDate {
            TLocalDate(year: y, month: mo, day: min(d, TYearMonth(year: y, month: mo).daysInMonth()))
        }
        if let y = Int(year), !year.isEmpty { return build(y) }
        let thisYear = build(today.year)
        return thisYear < today ? build(today.year + 1) : thisYear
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

    private static func hourOf(_ s: String) -> Int? {
        Int(s) ?? numWords.first(where: { $0.0 == s.lowercased() })?.1
    }

    /// Bare "at N" — the next sensible o'clock. 1–6 prefers PM (lunch/dinner times);
    /// 7–12 stays AM/noon; 13+ is already 24h. When every candidate today has
    /// passed, it lands on tomorrow. `now` = minutes since midnight, nil for tests.
    private static func inferAtHour(_ h: Int, now: Int?, today: TLocalDate)
        -> (mins: Int, date: TLocalDate?) {
        let preferPM = h <= 6
        let todayCands: [Int] = h >= 13 ? [h] : preferPM ? [h + 12, h] : [h]
        if let now, let c = todayCands.map({ $0 * 60 }).first(where: { $0 > now }) {
            return (c, nil)
        }
        let hour = h >= 13 ? h : preferPM ? h + 12 : h
        return (hour * 60, now == nil ? nil : today.addDays(1))
    }
}

private extension String {
    func removing(_ r: Range<String.Index>) -> String {
        replacingCharacters(in: r, with: " ")
    }
}

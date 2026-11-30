import XCTest
@testable import TandemCore

final class TandemCoreTests: XCTestCase {
    func testVersionIsPresent() {
        XCTAssertFalse(TandemCore.version.isEmpty)
    }

    // Spec worked example (03-finance.md §2.11): limit R7,000, spent R4,000 →
    // remaining R3,000, pctUsed 57.1%.
    func testBudgetWorkedExample() {
        let cat = TDCategory(id: "c.household", name: "Household", kind: .expense,
                             icon: "sofa.fill", colorKey: "q1", sortOrder: 1)
        let m = TYearMonth(year: 2026, month: 11)
        let budgets = [TDBudget(categoryID: cat.id, period: m.periodKey, limitMinor: 700_000)]
        let txn = TDTransaction(id: "t1", type: .expense, amountMinor: 400_000,
                                date: TLocalDate(year: 2026, month: 11, day: 10),
                                categoryID: cat.id, accountID: "a1", payee: "x")
        let lines = FinanceCalc.budgetLines(of: [txn], budgets: budgets, categories: [cat], month: m)
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].spent, 400_000)
        XCTAssertEqual(lines[0].remaining, 300_000)
        XCTAssertEqual(lines[0].pctUsed, 400.0 / 700.0, accuracy: 0.0001)
    }

    func testMoneyFormat() {
        XCTAssertEqual(TDMoney.zar(753_280), "R7\u{00A0}532.80")
        XCTAssertEqual(TDMoney.zar(-41_230), "\u{2212}R412.30")
        XCTAssertEqual(TDMoney.zarSigned(3_200_000), "+R32\u{00A0}000.00")
        XCTAssertEqual(TDMoney.parseMinor("45.5"), 4_550)
        XCTAssertEqual(TDMoney.parseMinor("45"), 4_500)
        XCTAssertNil(TDMoney.parseMinor(""))
        XCTAssertEqual(TDMoney.compact(110_000), "1.1k")
        XCTAssertEqual(TDMoney.compact(18_000), "180")
    }

    func testTransfersExcludedFromTotals() {
        let m = TYearMonth(year: 2026, month: 11)
        let txns = [
            TDTransaction(id: "e", type: .expense, amountMinor: 10_000,
                          date: TLocalDate(year: 2026, month: 11, day: 3), accountID: "a"),
            TDTransaction(id: "i", type: .income, amountMinor: 50_000,
                          date: TLocalDate(year: 2026, month: 11, day: 4), accountID: "a"),
            TDTransaction(id: "t", type: .transfer, amountMinor: 200_000,
                          date: TLocalDate(year: 2026, month: 11, day: 5),
                          accountID: "a", toAccountID: "b"),
        ]
        let s = FinanceCalc.summary(of: txns, month: m)
        XCTAssertEqual(s.spent, 10_000)
        XCTAssertEqual(s.income, 50_000)
        XCTAssertEqual(s.net, 40_000)
    }

    func testBudgetedIncomeCarryNext() {
        let m = TYearMonth(year: 2026, month: 11)
        let txns = [
            // Oct salary carried into Nov's budget
            TDTransaction(id: "oct", type: .income, amountMinor: 3_200_000,
                          date: TLocalDate(year: 2026, month: 10, day: 25),
                          categoryID: "salary", accountID: "a", carryNext: true),
            // Nov salary carried into Dec's budget — excluded from Nov budgeted income
            TDTransaction(id: "nov", type: .income, amountMinor: 3_200_000,
                          date: TLocalDate(year: 2026, month: 11, day: 25),
                          categoryID: "salary", accountID: "a", carryNext: true),
        ]
        XCTAssertEqual(FinanceCalc.budgetedIncome(of: txns, month: m), 3_200_000)
        // income(M) still counts both-month income normally for Nov = 32,000
        XCTAssertEqual(FinanceCalc.summary(of: txns, month: m).income, 3_200_000)
    }

    func testSuggest() {
        XCTAssertEqual(TDSuggest.expenseCategory(for: "CHECKERS Sixty60"), TDDemo.ns + ".cat.groceries")
        XCTAssertEqual(TDSuggest.expenseCategory(for: "Vida e Caffè"), TDDemo.ns + ".cat.eatingout")
        XCTAssertNil(TDSuggest.expenseCategory(for: "xyzzy"))
    }

    func testDemoSeedProducesData() {
        let d = TDDemo.seed(today: TLocalDate(year: 2026, month: 11, day: 26))
        XCTAssertGreaterThan(d.transactions.count, 20)
        XCTAssertFalse(d.categories.isEmpty)
        let s = FinanceCalc.summary(of: d.transactions, month: TYearMonth(year: 2026, month: 11))
        XCTAssertEqual(s.income, 3_200_000)
        XCTAssertGreaterThan(s.spent, 0)
    }


    // MARK: capture parse

    func testCaptureMoney() {
        let today = TLocalDate(year: 2026, month: 11, day: 26) // Thursday
        var p = TDCapture.parse("coffee R45 cash", preferred: .auto, today: today)
        XCTAssertEqual(p.kind, .expense)
        XCTAssertEqual(p.amountMinor, 4_500)
        XCTAssertEqual(p.title, "Coffee cash")
        p = TDCapture.parse("+500 refund takealot", preferred: .auto, today: today)
        XCTAssertEqual(p.kind, .income)
        XCTAssertEqual(p.amountMinor, 50_000)
        XCTAssertEqual(p.title, "Refund takealot")
    }

    func testCaptureEvent() {
        let today = TLocalDate(year: 2026, month: 11, day: 26) // Thursday
        let p = TDCapture.parse("lunch with Steven friday 12:30", preferred: .auto, today: today)
        XCTAssertEqual(p.kind, .event)
        XCTAssertEqual(p.date, TLocalDate(year: 2026, month: 11, day: 27))
        XCTAssertEqual(p.minutes, 12 * 60 + 30)
        XCTAssertEqual(p.title, "Lunch with Steven")
    }

    func testCaptureTaskAndNextWeek() {
        let today = TLocalDate(year: 2026, month: 11, day: 26) // Thursday
        var p = TDCapture.parse("book dentist next friday morning", preferred: .auto, today: today)
        XCTAssertEqual(p.kind, .event)   // auto: a parsed time upgrades it to an event
        XCTAssertEqual(p.date, TLocalDate(year: 2026, month: 12, day: 4))
        XCTAssertEqual(p.minutes, 9 * 60)
        p = TDCapture.parse("call mom", preferred: .task, today: today)
        XCTAssertEqual(p.kind, .task)
        XCTAssertNil(p.date)
        XCTAssertEqual(p.title, "Call mom")
    }

    func testCaptureAtHour() {
        let today = TLocalDate(year: 2026, month: 11, day: 26) // Thursday
        // "lunch at 1" said at 10:00 → 13:00 today (small hours prefer PM)
        var p = TDCapture.parse("lunch with emily at 1", preferred: .auto, today: today,
                                nowMinutes: 10 * 60)
        XCTAssertEqual(p.kind, .event)
        XCTAssertEqual(p.minutes, 13 * 60)
        XCTAssertEqual(p.title, "Lunch with emily")
        // same phrase said at 15:00 → tomorrow 13:00
        p = TDCapture.parse("lunch with emily at 1", preferred: .auto, today: today,
                            nowMinutes: 15 * 60)
        XCTAssertEqual(p.minutes, 13 * 60)
        XCTAssertEqual(p.date, today.addDays(1))
        // "at 9" at 08:00 → 09:00 today; at 22:00 → 09:00 tomorrow
        p = TDCapture.parse("meet at 9", preferred: .auto, today: today, nowMinutes: 8 * 60)
        XCTAssertEqual(p.minutes, 9 * 60)
        XCTAssertNil(p.date)
        p = TDCapture.parse("meet at 9", preferred: .auto, today: today, nowMinutes: 22 * 60)
        XCTAssertEqual(p.minutes, 9 * 60)
        XCTAssertEqual(p.date, today.addDays(1))
        // spoken word numbers + "o'clock"
        p = TDCapture.parse("call john at five o'clock", preferred: .auto, today: today,
                            nowMinutes: 10 * 60)
        XCTAssertEqual(p.minutes, 17 * 60)
        // explicit date stays: "tomorrow at 1" is not pulled back to today
        p = TDCapture.parse("dentist tomorrow at 1", preferred: .auto, today: today,
                            nowMinutes: 8 * 60)
        XCTAssertEqual(p.date, today.addDays(1))
        XCTAssertEqual(p.minutes, 13 * 60)
    }

    func testCaptureMonthNamesAndAllDay() {
        let today = TLocalDate(year: 2026, month: 11, day: 29)
        // "sammy's birthday on the 13th of december" → all-day event, Dec 13
        var p = TDCapture.parse("sammy's birthday on the 13th of december",
                                preferred: .auto, today: today)
        XCTAssertEqual(p.kind, .event)
        XCTAssertTrue(p.allDay)
        XCTAssertEqual(p.date, TLocalDate(year: 2026, month: 12, day: 13))
        XCTAssertEqual(p.title, "Sammy's birthday")
        // "december 13" / "13 dec" — month-first and day-first both work
        p = TDCapture.parse("sammy's birthday lunch on december 13 at 5 at spur",
                            preferred: .auto, today: today, nowMinutes: 10 * 60)
        XCTAssertEqual(p.kind, .event)
        XCTAssertFalse(p.allDay)
        XCTAssertEqual(p.date, TLocalDate(year: 2026, month: 12, day: 13))
        XCTAssertEqual(p.minutes, 17 * 60)
        XCTAssertEqual(p.location, "spur")
        // a past month rolls to next year
        p = TDCapture.parse("party on 10 january", preferred: .auto,
                            today: TLocalDate(year: 2026, month: 12, day: 30))
        XCTAssertEqual(p.date, TLocalDate(year: 2027, month: 1, day: 10))
        // explicit year honored
        p = TDCapture.parse("anniversary on 5 june 2030", preferred: .auto, today: today)
        XCTAssertEqual(p.date, TLocalDate(year: 2030, month: 6, day: 5))
        // date + no time + Event chip → all-day even without a keyword
        p = TDCapture.parse("conference friday", preferred: .event, today: today)
        XCTAssertTrue(p.allDay)
        // "buy birthday gift" with no date stays a plain task
        p = TDCapture.parse("buy birthday gift for sammy", preferred: .auto, today: today)
        XCTAssertEqual(p.kind, .task)
        XCTAssertFalse(p.allDay)
    }
}

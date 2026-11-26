import Foundation

/// Deterministic demo data — the pack the app ships with (architecture §12).
/// Seeded relative to the current month so the demo always looks alive.
public struct TDDemoData {
    public var accounts: [TDAccount] = []
    public var categories: [TDCategory] = []
    public var budgets: [TDBudget] = []
    public var transactions: [TDTransaction] = []
    public var upcoming: [TDUpcoming] = []

    public init() {}
}

public enum TDDemo {
    public static let ns = "tandem.demo" // id namespace prefix

    public static func categories() -> [TDCategory] {
        var order = 0
        func c(_ id: String, _ name: String, _ kind: TDCategoryKind, _ icon: String, _ color: String, _ sys: Bool = false) -> TDCategory {
            order += 1
            return TDCategory(id: ns + ".cat." + id, name: name, kind: kind, icon: icon, colorKey: color, sortOrder: order, isSystem: sys)
        }
        return [
            c("household", "Household", .expense, "sofa.fill", "q1"),
            c("groceries", "Groceries", .expense, "cart.fill", "money"),
            c("transport", "Transport & fuel", .expense, "fuelpump.fill", "info"),
            c("eatingout", "Eating out", .expense, "fork.knife", "violet"),
            c("entertainment", "Entertainment", .expense, "gamecontroller.fill", "warning"),
            c("subscriptions", "Subscriptions", .expense, "repeat", "info"),
            c("internet", "Internet & phone", .expense, "wifi", "info"),
            c("health", "Health", .expense, "cross.case.fill", "negative"),
            c("electricity", "Electricity", .expense, "bolt.fill", "warning"),
            c("insurance", "Insurance", .expense, "shield.fill", "info"),
            c("lifestyle", "Lifestyle", .expense, "sparkles", "violet"),
            c("clothing", "Clothing", .expense, "tshirt.fill", "violet"),
            c("gifts", "Gifts", .expense, "gift.fill", "warning"),
            c("rent", "Rent", .expense, "house.fill", "q1"),
            c("savings", "Savings", .expense, "banknote.fill", "money"),
            c("other", "Other", .expense, "ellipsis.circle.fill", "q4"),
            c("uncategorised", "Uncategorised", .expense, "questionmark.circle", "q4", true),
            c("salary", "Salary", .income, "briefcase.fill", "money"),
            c("sideincome", "Side income", .income, "hammer.fill", "info"),
            c("refunds", "Refunds", .income, "arrow.uturn.left.circle.fill", "info"),
            c("otherincome", "Other income", .income, "plus.circle.fill", "q4"),
            c("balanceadj", "Balance adjustment", .income, "slider.horizontal.3", "q4", true),
        ]
    }

    public static func accounts() -> [TDAccount] {
        [
            TDAccount(id: ns + ".acc.cash", name: "Cash", type: "cash", openingMinor: 150_000, icon: "banknote", colorKey: "money"),
            TDAccount(id: ns + ".acc.cheque", name: "Cheque", type: "cheque", openingMinor: 0, icon: "creditcard", colorKey: "info", isDefault: true),
            TDAccount(id: ns + ".acc.savings", name: "Savings", type: "savings", openingMinor: 4_500_000, icon: "banknote.fill", colorKey: "violet"),
        ]
    }

    /// Monthly budgets for `month` (also seeded for the previous month so carry works).
    public static func budgets(month m: TYearMonth) -> [TDBudget] {
        let cat = ns + ".cat."
        func b(_ c: String, _ period: String, _ limit: Int64) -> TDBudget {
            TDBudget(categoryID: cat + c, period: period, limitMinor: limit)
        }
        return [
            b("household", m.periodKey, 700_000),
            b("groceries", m.periodKey, 250_000),
            b("transport", m.periodKey, 100_000),
            b("eatingout", m.periodKey, 80_000),
            b("entertainment", m.periodKey, 45_000),
            b("subscriptions", m.periodKey, 70_000),
            // previous month rows give the compare figure context
            b("household", m.previous.periodKey, 700_000),
            b("groceries", m.previous.periodKey, 250_000),
            b("transport", m.previous.periodKey, 100_000),
            b("eatingout", m.previous.periodKey, 80_000),
            b("entertainment", m.previous.periodKey, 45_000),
            b("subscriptions", m.previous.periodKey, 70_000),
        ]
    }

    /// Demo transactions for `month`, seeded only up to `today.day` when the
    /// month is the current one (so the demo never invents the future).
    public static func transactions(month m: TYearMonth, today: TLocalDate) -> [TDTransaction] {
        let cat = ns + ".cat."
        let cheque = ns + ".acc.cheque"
        let cash = ns + ".acc.cash"
        let savings = ns + ".acc.savings"
        let isCurrent = m == today.yearMonth
        var txns: [TDTransaction] = []
        var n = 0

        func d(_ day: Int, _ type: TDTxType, _ rands: Double, _ catID: String?, _ acc: String,
               _ payee: String, _ notes: String = "", carryNext: Bool = false, to: String? = nil) {
            guard !isCurrent || day <= today.day else { return }
            guard day <= m.daysInMonth() else { return }
            n += 1
            txns.append(TDTransaction(
                id: ns + ".txn." + m.periodKey + "." + String(n),
                type: type, amountMinor: Int64((rands * 100).rounded()),
                date: TLocalDate(year: m.year, month: m.month, day: day),
                categoryID: catID.map { cat + $0 }, accountID: acc, toAccountID: to,
                payee: payee, notes: notes, carryNext: carryNext))
        }

        // ---- October-style previous month (for the compare figure + carry) ----
        if m.previous.year > 2000 { /* always true; kept symmetrical with month below */ }
        let p = m.previous
        var pn = 0
        func pd(_ day: Int, _ type: TDTxType, _ rands: Double, _ catID: String?, _ payee: String, carryNext: Bool = false) {
            pn += 1
            txns.append(TDTransaction(
                id: ns + ".txn." + p.periodKey + "." + String(pn),
                type: type, amountMinor: Int64((rands * 100).rounded()),
                date: TLocalDate(year: p.year, month: p.month, day: min(day, p.daysInMonth())),
                categoryID: catID.map { cat + $0 }, accountID: cheque,
                payee: payee, carryNext: carryNext))
        }
        pd(1, .expense, 199.00, "subscriptions", "Netflix")
        pd(3, .expense, 420.00, "groceries", "Woolworths")
        pd(6, .expense, 640.00, "transport", "Engen")
        pd(9, .expense, 175.00, "internet", "Vodacom")
        pd(10, .expense, 680.00, "groceries", "Checkers")
        pd(12, .expense, 1450.00, "household", "Takealot")
        pd(14, .expense, 240.00, "entertainment", "Ster Kinekor")
        pd(15, .expense, 79.99, "subscriptions", "Spotify")
        pd(15, .expense, 99.00, "subscriptions", "Showmax")
        pd(18, .expense, 390.00, "groceries", "Checkers")
        pd(18, .expense, 220.00, "health", "Clicks")
        pd(20, .expense, 5200.00, "lifestyle", "Airlink — flights")
        pd(21, .expense, 260.00, "eatingout", "Nando's")
        pd(24, .expense, 315.00, "groceries", "Woolworths")
        pd(24, .expense, 44.99, "subscriptions", "iCloud+")
        pd(25, .income, 32000.00, "salary", "Salary — Mint", carryNext: true)

        // ---- current month ----
        d(1, .expense, 199.00, "subscriptions", cheque, "Netflix")
        d(2, .expense, 180.00, "groceries", cheque, "Checkers")
        d(3, .expense, 1100.00, "household", cheque, "Builders Warehouse")
        d(4, .expense, 340.00, "groceries", cheque, "Checkers")
        d(5, .expense, 282.30, "groceries", cheque, "Woolworths")
        d(6, .expense, 620.00, "transport", cheque, "Engen")
        d(6, .expense, 44.99, "subscriptions", cheque, "iCloud+")
        d(7, .expense, 210.00, "eatingout", cheque, "Nando's")
        d(9, .expense, 175.00, "internet", cheque, "Vodacom")
        d(9, .expense, 95.00, "eatingout", cash, "Vida e Caffè")
        d(10, .expense, 540.00, "groceries", cheque, "Checkers")
        d(11, .expense, 2010.00, "household", cheque, "Takealot")
        d(11, .expense, 99.99, "entertainment", cheque, "Steam")
        d(12, .expense, 200.00, "groceries", cheque, "Woolworths")
        d(13, .expense, 81.99, "subscriptions", cheque, "YouTube Premium")
        d(13, .expense, 68.01, "eatingout", cash, "Vida e Caffè")
        d(15, .expense, 79.99, "subscriptions", cheque, "Spotify")
        d(15, .expense, 130.01, "eatingout", cheque, "Uber Eats")
        d(16, .expense, 890.00, "household", cheque, "Makro")
        d(17, .expense, 265.00, "health", cheque, "Clicks")
        d(19, .expense, 705.00, "health", cheque, "Dis-Chem")
        d(20, .expense, 380.00, "entertainment", cheque, "Ster Kinekor")
        d(23, .expense, 120.00, "transport", cheque, "Engen")
        d(23, .transfer, 5000.00, nil, cheque, "Cheque → Savings", to: savings)
        d(24, .expense, 99.00, "subscriptions", cheque, "Showmax")
        d(24, .expense, 211.00, "groceries", cheque, "Woolworths")
        d(25, .expense, 412.30, "groceries", cheque, "Checkers")
        d(25, .expense, 45.00, "eatingout", cash, "Vida e Caffè")
        d(25, .expense, 118.50, "transport", cheque, "Uber")
        d(25, .income, 32000.00, "salary", cheque, "Salary — Mint", carryNext: true)

        return txns
    }

    /// Upcoming scheduled items (FIN-6: not posted, never counted).
    public static func upcoming(after month: TYearMonth) -> [TDUpcoming] {
        let n = month.next
        let cat = ns + ".cat."
        let cheque = ns + ".acc.cheque"
        return [
            TDUpcoming(id: ns + ".up.netflix." + n.periodKey, name: "Netflix",
                       date: TLocalDate(year: n.year, month: n.month, day: 1),
                       amountMinor: 19_900, categoryID: cat + "subscriptions", accountID: cheque),
            TDUpcoming(id: ns + ".up.rent." + n.periodKey, name: "Rent",
                       date: TLocalDate(year: n.year, month: n.month, day: 1),
                       amountMinor: 950_000, categoryID: cat + "rent", accountID: cheque),
        ]
    }

    public static func seed(today: TLocalDate = .today()) -> TDDemoData {
        var d = TDDemoData()
        d.accounts = accounts()
        d.categories = categories()
        d.budgets = budgets(month: today.yearMonth)
        d.transactions = transactions(month: today.yearMonth, today: today)
        d.upcoming = upcoming(after: today.yearMonth)
        return d
    }
}

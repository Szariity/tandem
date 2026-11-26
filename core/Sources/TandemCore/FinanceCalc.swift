import Foundation

/// Money calculations for a month — all pure functions over in-memory rows
/// (03-finance.md §2). The repository layer feeds arrays; results feed views.
public enum FinanceCalc {

    public enum Pace: String { case under, onTrack = "on_track", over }

    public struct CategorySpend: Equatable {
        public let category: TDCategory
        public let amount: Int64
        public let count: Int
        public let share: Double    // 0…1 of spent(M)
    }

    public struct BudgetLine: Equatable {
        public let category: TDCategory
        public let limit: Int64
        public let spent: Int64
        public var remaining: Int64 { limit - spent }
        public var pctUsed: Double { limit > 0 ? Double(spent) / Double(limit) : (spent > 0 ? 1.0 : 0) }
        public var isOver: Bool { spent > limit }
    }

    public struct MonthSummary: Equatable {
        public var income: Int64 = 0
        public var spent: Int64 = 0
        public var net: Int64 { income - spent }
        public var spentByDay: [Int: Int64] = [:]
        public var incomeDays: Set<Int> = []
        public var txnCount: Int = 0
    }

    private static func inMonth(_ t: TDTransaction, _ m: TYearMonth) -> Bool {
        t.date.yearMonth == m
    }

    /// income(M), spent(M), per-day expense totals + income markers; transfers excluded.
    public static func summary(of txns: [TDTransaction], month m: TYearMonth) -> MonthSummary {
        var s = MonthSummary()
        for t in txns where inMonth(t, m) {
            switch t.type {
            case .income:
                s.income += t.amountMinor
                s.incomeDays.insert(t.date.day)
            case .expense:
                s.spent += t.amountMinor
                s.spentByDay[t.date.day, default: 0] += t.amountMinor
            case .transfer:
                break
            }
            s.txnCount += 1
        }
        return s
    }

    /// spent(M) minus spent(M−1) up to the same day-of-month ("R1,212 less than Oct to date").
    public static func compareToLastMonth(of txns: [TDTransaction], month m: TYearMonth, today: TLocalDate) -> Int64 {
        let cur = summary(of: txns, month: m).spent
        let prev = summary(of: txns, month: m.previous)
        var prevToDay: Int64 = 0
        for t in txns where t.type == .expense && inMonth(t, m.previous) && t.date.day <= today.day {
            prevToDay += t.amountMinor
        }
        _ = prev
        return cur - prevToDay // negative = spent less than last month to date
    }

    /// spentByCategory(M), sorted desc. Shares are exact fractions; caller rounds.
    public static func categorySpends(of txns: [TDTransaction], categories: [TDCategory], month m: TYearMonth) -> [CategorySpend] {
        var totals: [String: (Int64, Int)] = [:]
        var spentTotal: Int64 = 0
        for t in txns where t.type == .expense && inMonth(t, m) {
            let key = t.categoryID ?? "uncategorised"
            totals[key, default: (0, 0)].0 += t.amountMinor
            totals[key, default: (0, 0)].1 += 1
            spentTotal += t.amountMinor
        }
        return totals.compactMap { (cid, v) in
            guard let cat = categories.first(where: { $0.id == cid }) else { return nil }
            return CategorySpend(category: cat, amount: v.0, count: v.1,
                                 share: spentTotal > 0 ? Double(v.0) / Double(spentTotal) : 0)
        }.sorted { $0.amount > $1.amount }
    }

    /// limit(c, M): row for (c,M) else most recent earlier repeating row (§2.4).
    public static func limit(for catID: String, budgets: [TDBudget], month m: TYearMonth) -> TDBudget? {
        if let exact = budgets.first(where: { $0.categoryID == catID && $0.period == m.periodKey }) {
            return exact
        }
        // find the latest earlier budget row that repeats
        let earlier = budgets
            .filter { $0.categoryID == catID && $0.repeats && $0.period < m.periodKey }
            .sorted { $0.period > $1.period }
        guard let base = earlier.first else { return nil }
        // only valid if no gap: every month after base.period must still be covered by repeats
        // (repeats=1 carries forward until overridden, so a base row always carries unless
        //  a nearer non-repeating row exists — handled because we take the nearest earlier)
        return TDBudget(categoryID: catID, period: m.periodKey, limitMinor: base.limitMinor, repeats: true)
    }

    /// Budget lines for every expense category that has a limit in M, sorted by category order.
    public static func budgetLines(of txns: [TDTransaction], budgets: [TDBudget], categories: [TDCategory], month m: TYearMonth) -> [BudgetLine] {
        var spentByCat: [String: Int64] = [:]
        for t in txns where t.type == .expense && inMonth(t, m) {
            spentByCat[t.categoryID ?? "uncategorised", default: 0] += t.amountMinor
        }
        var lines: [BudgetLine] = []
        for cat in categories where cat.kind == .expense && !cat.isSystem {
            guard let b = limit(for: cat.id, budgets: budgets, month: m) else { continue }
            lines.append(BudgetLine(category: cat, limit: b.limitMinor, spent: spentByCat[cat.id] ?? 0))
        }
        return lines.sorted { $0.category.sortOrder < $1.category.sortOrder }
    }

    /// Unbudgeted spend = spent(M) − Σ spent over budgeted categories (§2.7).
    public static func unbudgetedSpent(of txns: [TDTransaction], budgets: [TDBudget], categories: [TDCategory], month m: TYearMonth) -> Int64 {
        let total = summary(of: txns, month: m).spent
        let budgetedSpent = budgetLines(of: txns, budgets: budgets, categories: categories, month: m)
            .reduce(0) { $0 + $1.spent }
        return total - budgetedSpent
    }

    /// totalBudget(M) — sum of category limits in M.
    public static func totalBudget(budgets: [TDBudget], categories: [TDCategory], month m: TYearMonth) -> Int64 {
        categories.filter { $0.kind == .expense && !$0.isSystem }
            .compactMap { limit(for: $0.id, budgets: budgets, month: m)?.limitMinor }
            .reduce(0, +)
    }

    /// Pace (§2.9): expected = totalBudget × dayOfMonth/daysInMonth.
    public static func pace(spent: Int64, totalBudget: Int64, month m: TYearMonth, today: TLocalDate) -> Pace? {
        guard totalBudget > 0, m == today.yearMonth else { return nil }
        let dim = m.daysInMonth()
        let expected = Double(totalBudget) * Double(today.day) / Double(dim)
        if Double(spent) <= expected * 0.95 { return .under }
        if Double(spent) >= expected * 1.05 { return .over }
        return .onTrack
    }

    /// Daily allowance (§2.8): remaining budgeted money ÷ days left incl. today.
    public static func dailyAllowance(totalBudget: Int64, totalSpentBudgeted: Int64, today: TLocalDate) -> (minor: Int64, daysLeft: Int)? {
        let dim = today.yearMonth.daysInMonth()
        let daysLeft = dim - today.day + 1
        guard daysLeft > 0 else { return nil }
        return (Swift.max(0, totalBudget - totalSpentBudgeted) / Int64(daysLeft), daysLeft)
    }

    /// budgetedIncome(M) (§2.12): income(M) − carry_next in M + carry_next in M−1.
    public static func budgetedIncome(of txns: [TDTransaction], month m: TYearMonth) -> Int64 {
        var total: Int64 = 0
        for t in txns where t.type == .income {
            if inMonth(t, m) && !t.carryNext { total += t.amountMinor }
            if inMonth(t, m.previous) && t.carryNext { total += t.amountMinor }
        }
        return total
    }

    /// Account balance = opening + income − expense ± transfers (FIN-1).
    public static func balance(of accountID: String, accounts: [TDAccount], txns: [TDTransaction]) -> Int64 {
        guard let acc = accounts.first(where: { $0.id == accountID }) else { return 0 }
        var bal = acc.openingMinor
        for t in txns {
            switch t.type {
            case .income where t.accountID == accountID: bal += t.amountMinor
            case .expense where t.accountID == accountID: bal -= t.amountMinor
            case .transfer:
                if t.accountID == accountID { bal -= t.amountMinor }
                if t.toAccountID == accountID { bal += t.amountMinor }
            default: break
            }
        }
        return bal
    }
}

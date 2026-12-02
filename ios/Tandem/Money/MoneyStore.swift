import SwiftUI
import TandemCore

/// Money data — GRDB-backed via MoneyRepository; falls back to in-memory demo
/// data if the database can't open (same surface either way).
@Observable
final class MoneyStore {
    private let repo: MoneyRepository?

    var accounts: [TDAccount]
    var categories: [TDCategory]
    var budgets: [TDBudget]
    var transactions: [TDTransaction]
    var upcoming: [TDUpcoming]
    /// Live recurring rules (paused included) for the manager list.
    var rules: [MoneyRepository.TDRecurringRule] = []

    /// Selected month — global to the Money tab, persists across sub-views (FIN-5).
    var month: TYearMonth = .current()
    /// Day filter applied when a calendar cell is tapped (Overview → Transactions).
    var dayFilter: Int? = nil

    init(repository: MoneyRepository?) {
        repo = repository
        let d = repository?.load() ?? TDDemo.seed()
        accounts = d.accounts
        categories = d.categories
        budgets = d.budgets
        transactions = d.transactions
        upcoming = d.upcoming
        rules = repo?.loadRules() ?? []
    }

    func resetDemo() {
        try? repo?.resetDemo()
        let d = repo?.load() ?? TDDemo.seed()
        accounts = d.accounts; categories = d.categories; budgets = d.budgets
        transactions = d.transactions; upcoming = d.upcoming
        rules = repo?.loadRules() ?? []
        month = .current(); dayFilter = nil
    }

    /// Refresh demo txn/scheduled rows only — real data untouched.
    func refreshDemo() {
        try? repo?.refreshDemo()
        let d = repo?.load() ?? TDDemo.seed()
        accounts = d.accounts; categories = d.categories; budgets = d.budgets
        transactions = d.transactions; upcoming = d.upcoming
        rules = repo?.loadRules() ?? []
    }

    /// Pause/resume a recurring rule; occurrences stop materializing while paused.
    func setRulePaused(_ rule: MoneyRepository.TDRecurringRule, _ paused: Bool) {
        try? repo?.setRulePaused(id: rule.id, paused)
        rules = repo?.loadRules() ?? rules
    }

    /// Delete a recurring rule and its unpaid scheduled occurrences.
    func deleteRule(_ rule: MoneyRepository.TDRecurringRule) {
        try? repo?.deleteRule(id: rule.id)
        rules = repo?.loadRules() ?? rules
        upcoming = repo?.load().upcoming ?? upcoming
    }

    // MARK: queries (delegate to FinanceCalc)

    var summary: FinanceCalc.MonthSummary { FinanceCalc.summary(of: transactions, month: month) }
    var categorySpends: [FinanceCalc.CategorySpend] { FinanceCalc.categorySpends(of: transactions, categories: categories, month: month) }
    var budgetLines: [FinanceCalc.BudgetLine] { FinanceCalc.budgetLines(of: transactions, budgets: budgets, categories: categories, month: month) }
    var totalBudget: Int64 { FinanceCalc.totalBudget(budgets: budgets, categories: categories, month: month) }
    var unbudgetedSpent: Int64 { FinanceCalc.unbudgetedSpent(of: transactions, budgets: budgets, categories: categories, month: month) }
    var budgetedIncome: Int64 { FinanceCalc.budgetedIncome(of: transactions, month: month) }

    var totalSpentBudgeted: Int64 { budgetLines.reduce(0) { $0 + $1.spent } }

    var pace: FinanceCalc.Pace? {
        FinanceCalc.pace(spent: totalSpentBudgeted, totalBudget: totalBudget,
                         month: month, today: .today())
    }

    var allowance: (minor: Int64, daysLeft: Int)? {
        FinanceCalc.dailyAllowance(totalBudget: totalBudget,
                                   totalSpentBudgeted: totalSpentBudgeted, today: .today())
    }

    var vsLastMonth: Int64 {
        FinanceCalc.compareToLastMonth(of: transactions, month: month, today: .today())
    }

    func balance(of accountID: String) -> Int64 {
        FinanceCalc.balance(of: accountID, accounts: accounts, txns: transactions)
    }

    var defaultAccount: TDAccount? {
        accounts.first(where: { $0.isDefault }) ?? accounts.first
    }

    func category(_ id: String?) -> TDCategory? {
        categories.first(where: { $0.id == id })
    }

    func account(_ id: String) -> TDAccount? {
        accounts.first(where: { $0.id == id })
    }

    func expenseCategories() -> [TDCategory] {
        categories.filter { $0.kind == .expense && !$0.isSystem }.sorted { $0.sortOrder < $1.sortOrder }
    }
    func incomeCategories() -> [TDCategory] {
        categories.filter { $0.kind == .income && !$0.isSystem }.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// Upcoming items within ~35 days, soonest first.
    var upcomingSoon: [TDUpcoming] {
        let today = TLocalDate.today()
        return upcoming.filter { $0.date >= today }.sorted { $0.date < $1.date }
    }

    // MARK: payee memory

    /// Learned category for a payee (nil = unknown) — used to prefill capture + forms.
    func categoryFor(payee: String) -> String? { repo?.payeeCategory(payee) }

    func learnedPayees() -> [(id: String, payee: String, categoryID: String, count: Int)] {
        repo?.learnedPayees() ?? []
    }

    func forgetPayee(id: String) { repo?.softDelete("payee_memory", id: id) }

    // MARK: mutations (write-through to the repository, then memory)

    @discardableResult
    func add(_ txn: TDTransaction) -> TDTransaction {
        if let i = transactions.firstIndex(where: { $0.id == txn.id }) {
            transactions[i] = txn
        } else {
            transactions.append(txn)
        }
        repo?.saveTxn(txn)
        return txn
    }

    func delete(id: String) -> TDTransaction? {
        guard let i = transactions.firstIndex(where: { $0.id == id }) else { return nil }
        repo?.softDelete("txn", id: id)
        return transactions.remove(at: i)
    }

    func restore(_ txn: TDTransaction) {
        repo?.restore("txn", id: txn.id)
        if !transactions.contains(where: { $0.id == txn.id }) {
            transactions.append(txn)
        }
    }

    /// Post an upcoming item as a real transaction ("Mark paid").
    func markPaid(_ up: TDUpcoming) {
        let txn = TDTransaction(
            id: UUID().uuidString, type: up.type, amountMinor: up.amountMinor,
            date: up.date < .today() ? .today() : up.date,
            categoryID: up.categoryID, accountID: up.accountID,
            payee: up.name, notes: "")
        transactions.append(txn)
        repo?.markPaid(up, txn: txn)
        upcoming.removeAll { $0.id == up.id }
    }

    /// Capture "netflix R199 monthly" → a recurring_rule + scheduled occurrences.
    /// Each due date lands in Upcoming; Mark paid posts the actual txn.
    func addRecurring(name: String, type: TDTxType, amountMinor: Int64, rrule: String, seriesStart: TLocalDate) {
        let ruleID = UUID().uuidString
        repo?.addRecurringRule(id: ruleID, name: name.isEmpty ? "Recurring" : name, type: type,
                               amountMinor: amountMinor,
                               categoryID: TDDemo.ns + ".cat.uncategorised",
                               accountID: defaultAccount?.id ?? "",
                               rrule: rrule, seriesStart: seriesStart)
        upcoming = (repo?.load().upcoming ?? upcoming)
    }
}

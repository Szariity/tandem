import SwiftUI
import TandemCore

/// In-memory Money data for the playable slice — a GRDB-backed repository
/// swaps in behind this same API next (foundation milestone M2.2).
@Observable
final class MoneyStore {
    var accounts: [TDAccount]
    var categories: [TDCategory]
    var budgets: [TDBudget]
    var transactions: [TDTransaction]
    var upcoming: [TDUpcoming]

    /// Selected month — global to the Money tab, persists across sub-views (FIN-5).
    var month: TYearMonth = .current()
    /// Day filter applied when a calendar cell is tapped (Overview → Transactions).
    var dayFilter: Int? = nil

    init(seed demo: Bool = true) {
        let d = demo ? TDDemo.seed() : TDDemoData()
        accounts = d.accounts
        categories = d.categories
        budgets = d.budgets
        transactions = d.transactions
        upcoming = d.upcoming
    }

    func resetDemo() {
        let d = TDDemo.seed()
        accounts = d.accounts; categories = d.categories; budgets = d.budgets
        transactions = d.transactions; upcoming = d.upcoming
        month = .current(); dayFilter = nil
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

    // MARK: mutations

    @discardableResult
    func add(_ txn: TDTransaction) -> TDTransaction {
        transactions.append(txn)
        return txn
    }

    func delete(id: String) -> TDTransaction? {
        guard let i = transactions.firstIndex(where: { $0.id == id }) else { return nil }
        return transactions.remove(at: i)
    }

    func restore(_ txn: TDTransaction) {
        transactions.append(txn)
    }

    /// Post an upcoming item as a real transaction ("Mark paid").
    func markPaid(_ up: TDUpcoming) {
        let txn = TDTransaction(
            id: UUID().uuidString, type: .expense, amountMinor: up.amountMinor,
            date: up.date < .today() ? .today() : up.date,
            categoryID: up.categoryID, accountID: up.accountID,
            payee: up.name, notes: "")
        transactions.append(txn)
        upcoming.removeAll { $0.id == up.id }
    }
}

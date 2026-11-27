import Foundation
import GRDB
import TandemCore

/// GRDB-backed Money persistence behind the same calls MoneyStore already makes.
/// Domain structs stay storage-agnostic; sync columns live only at the row level.
final class MoneyRepository {
    let db: TandemDatabase

    init(db: TandemDatabase) { self.db = db }

    /// Default repository — nil if the database can't open (caller falls back to in-memory).
    static func makeDefault() -> MoneyRepository? {
        guard let db = try? TandemDatabase() else { return nil }
        let repo = MoneyRepository(db: db)
        try? repo.seedIfNeeded()
        return repo
    }

    // MARK: seed

    private func kv(_ key: String) throws -> String? {
        try db.read { d in try String.fetchOne(d, sql: "SELECT value FROM kv WHERE key = ?", arguments: [key]) }
    }

    private func setKV(_ key: String, _ value: String) throws {
        try db.write { d in
            try d.execute(sql: "INSERT INTO kv (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value", arguments: [key, value])
        }
    }

    func seedIfNeeded() throws {
        if try kv("demo_seeded") == "1" { return }
        let demo = TDDemo.seed()
        try db.write { d in
            for a in demo.accounts { try insertAccount(a, d) }
            for c in demo.categories { try insertCategory(c, d) }
            for b in demo.budgets { try insertBudget(b, d) }
            for t in demo.transactions { try insertTxn(t, d) }
            for u in demo.upcoming { try insertScheduled(u, d) }
        }
        try setKV("demo_seeded", "1")
    }

    func resetDemo() throws {
        let demo = TDDemo.seed()
        try db.write { d in
            for table in ["txn", "scheduled_txn", "budget", "account", "category"] {
                try d.execute(sql: "DELETE FROM \(table)")
            }
            for a in demo.accounts { try insertAccount(a, d) }
            for c in demo.categories { try insertCategory(c, d) }
            for b in demo.budgets { try insertBudget(b, d) }
            for t in demo.transactions { try insertTxn(t, d) }
            for u in demo.upcoming { try insertScheduled(u, d) }
        }
    }

    // MARK: load

    func load() -> TDDemoData {
        var d = TDDemoData()
        d.accounts = (try? db.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM account WHERE deleted_at IS NULL ORDER BY sort_order")
                .map(accountFrom)
        }) ?? []
        d.categories = (try? db.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM category WHERE deleted_at IS NULL ORDER BY sort_order")
                .map(categoryFrom)
        }) ?? []
        d.budgets = (try? db.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM budget WHERE deleted_at IS NULL")
                .map { TDBudget(categoryID: $0["category_id"], period: $0["period"],
                                limitMinor: $0["limit_minor"], repeats: ($0["repeats"] as Int) != 0) }
        }) ?? []
        d.transactions = (try? db.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM txn WHERE deleted_at IS NULL ORDER BY date DESC")
                .compactMap(txnFrom)
        }) ?? []
        d.upcoming = (try? db.read { db in
            try Row.fetchAll(db, sql: """
                SELECT s.*, r.name AS rule_name, r.amount_minor, r.category_id, r.account_id
                FROM scheduled_txn s JOIN recurring_rule r ON r.id = s.rule_id
                WHERE s.deleted_at IS NULL AND s.status = 'due' ORDER BY s.due_date
                """).compactMap(scheduledFrom)
        }) ?? []
        return d
    }

    // MARK: mutations

    func saveTxn(_ t: TDTransaction) {
        try? db.write { d in
            try d.execute(sql: "DELETE FROM txn WHERE id = ?", arguments: [t.id])
            try insertTxn(t, d)
        }
    }

    func softDelete(_ table: String, id: String) {
        try? db.write { d in
            try d.execute(sql: "UPDATE \(table) SET deleted_at = ?, updated_at = ?, dirty = 1 WHERE id = ?",
                          arguments: [TandemDatabase.now(), TandemDatabase.now(), id])
        }
    }

    func restore(_ table: String, id: String) {
        try? db.write { d in
            try d.execute(sql: "UPDATE \(table) SET deleted_at = NULL, updated_at = ?, dirty = 1 WHERE id = ?",
                          arguments: [TandemDatabase.now(), id])
        }
    }

    /// Post a scheduled item ("Mark paid"): real txn + scheduled_txn → posted.
    func markPaid(_ up: TDUpcoming, txn: TDTransaction) {
        try? db.write { d in
            try insertTxn(txn, d)
            try d.execute(sql: "UPDATE scheduled_txn SET status = 'posted', txn_id = ?, updated_at = ?, dirty = 1 WHERE id = ?",
                          arguments: [txn.id, TandemDatabase.now(), up.id])
        }
    }

    // MARK: row mapping

    private func accountFrom(_ r: Row) -> TDAccount {
        TDAccount(id: r["id"], name: r["name"], type: r["type"],
                  openingMinor: r["opening_balance_minor"], icon: r["icon"] ?? "banknote",
                  colorKey: r["color"] ?? "info", isDefault: (r["is_default"] as Int) != 0,
                  includeInNet: (r["include_in_net"] as Int) != 0)
    }

    private func categoryFrom(_ r: Row) -> TDCategory {
        TDCategory(id: r["id"], name: r["name"],
                   kind: (r["kind"] as String) == "income" ? .income : .expense,
                   icon: r["icon"] ?? "questionmark.circle", colorKey: r["color"] ?? "q4",
                   sortOrder: Int(r["sort_order"] as Double), isSystem: (r["is_system"] as Int) != 0)
    }

    private func txnFrom(_ r: Row) -> TDTransaction? {
        guard let date = TLocalDate(iso: r["date"]) else { return nil }
        let type: TDTxType = switch r["type"] as String {
        case "income": .income
        case "transfer": .transfer
        default: .expense
        }
        return TDTransaction(id: r["id"], type: type, amountMinor: r["amount_minor"], date: date,
                             categoryID: r["category_id"], accountID: r["account_id"],
                             toAccountID: r["to_account_id"], payee: r["payee"], notes: r["notes"],
                             carryNext: (r["carry_next"] as Int) != 0)
    }

    private func scheduledFrom(_ r: Row) -> TDUpcoming? {
        guard let due = TLocalDate(iso: r["due_date"]) else { return nil }
        return TDUpcoming(id: r["id"], name: r["rule_name"], date: due,
                          amountMinor: r["amount_minor"], categoryID: r["category_id"],
                          accountID: r["account_id"])
    }

    // MARK: inserts (called inside a write transaction)

    private func insertAccount(_ a: TDAccount, _ d: Database) throws {
        try d.execute(sql: """
            INSERT INTO account (id, created_at, updated_at, name, type, opening_balance_minor, color, icon, include_in_net, is_default, sort_order)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [a.id, TandemDatabase.now(), TandemDatabase.now(), a.name, a.type,
                             a.openingMinor, a.colorKey, a.icon, a.includeInNet ? 1 : 0, a.isDefault ? 1 : 0, 0])
    }

    private func insertCategory(_ c: TDCategory, _ d: Database) throws {
        try d.execute(sql: """
            INSERT INTO category (id, created_at, updated_at, name, kind, icon, color, is_system, sort_order)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [c.id, TandemDatabase.now(), TandemDatabase.now(), c.name,
                             c.kind.rawValue, c.icon, c.colorKey, c.isSystem ? 1 : 0, c.sortOrder])
    }

    private func insertBudget(_ b: TDBudget, _ d: Database) throws {
        try d.execute(sql: """
            INSERT INTO budget (id, created_at, updated_at, category_id, period, limit_minor, repeats)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(category_id, period) DO UPDATE SET limit_minor = excluded.limit_minor, updated_at = excluded.updated_at, dirty = 1
            """, arguments: [b.id, TandemDatabase.now(), TandemDatabase.now(),
                             b.categoryID, b.period, b.limitMinor, b.repeats ? 1 : 0])
    }

    private func insertTxn(_ t: TDTransaction, _ d: Database) throws {
        try d.execute(sql: """
            INSERT INTO txn (id, created_at, updated_at, type, amount_minor, date, category_id, account_id, to_account_id, payee, notes, carry_next)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [t.id, TandemDatabase.now(), TandemDatabase.now(), t.type.rawValue,
                             t.amountMinor, t.date.iso, t.categoryID, t.accountID, t.toAccountID,
                             t.payee, t.notes, t.carryNext ? 1 : 0])
    }

    /// Demo "upcoming" rows are scheduled_txn rows backed by a recurring rule.
    private func insertScheduled(_ u: TDUpcoming, _ d: Database) throws {
        let ruleID = u.id.replacingOccurrences(of: ".up.", with: ".rule.")
        try d.execute(sql: """
            INSERT OR IGNORE INTO recurring_rule (id, created_at, updated_at, name, type, amount_minor, category_id, account_id, payee, rrule, series_start, autopost)
            VALUES (?, ?, ?, ?, 'expense', ?, ?, ?, ?, 'FREQ=MONTHLY', ?, 0)
            """, arguments: [ruleID, TandemDatabase.now(), TandemDatabase.now(), u.name,
                             u.amountMinor, u.categoryID, u.accountID, u.name, u.date.iso])
        try d.execute(sql: """
            INSERT OR IGNORE INTO scheduled_txn (id, created_at, updated_at, rule_id, occurrence_date, due_date, status)
            VALUES (?, ?, ?, ?, ?, ?, 'due')
            """, arguments: [u.id, TandemDatabase.now(), TandemDatabase.now(), ruleID, u.date.iso, u.date.iso])
    }
}

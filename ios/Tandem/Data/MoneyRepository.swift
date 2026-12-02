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

    /// Refresh ONLY demo-namespaced txn/scheduled rows with dates re-anchored
    /// to today — real transactions, accounts and categories are untouched.
    func refreshDemo() throws {
        let demo = TDDemo.seed()
        try db.write { d in
            try d.execute(sql: "DELETE FROM txn WHERE id LIKE 'tandem.demo.%'")
            try d.execute(sql: "DELETE FROM scheduled_txn WHERE id LIKE 'tandem.demo.%'")
            for t in demo.transactions { try insertTxn(t, d) }
            for u in demo.upcoming { try insertScheduled(u, d) }
        }
    }

    // MARK: load

    // MARK: recurring

    /// Expand each active recurring_rule into scheduled_txn rows across the
    /// window [seriesStart, today+35]. INSERT OR IGNORE on (rule_id,
    /// occurrence_date) makes re-runs idempotent. Called on every load so
    /// Upcoming is always materialized fresh.
    private func materializeRecurrences(today: TLocalDate) {
        struct Rule { let id, name, type, rrule: String; let amount: Int64
                      let cat: String?; let acct: String; let start: TLocalDate }
        let rules: [Rule] = (try? db.read { d in
            try Row.fetchAll(d, sql: "SELECT * FROM recurring_rule WHERE deleted_at IS NULL AND paused = 0")
                .compactMap { r -> Rule? in
                    guard let s = TLocalDate(iso: r["series_start"]) else { return nil }
                    return Rule(id: r["id"], name: r["name"], type: r["type"],
                                rrule: r["rrule"], amount: r["amount_minor"],
                                cat: r["category_id"], acct: r["account_id"], start: s)
                }
        }) ?? []
        guard !rules.isEmpty else { return }
        try? db.write { d in
            for r in rules {
                var date = r.start
                let end = today.addDays(35)
                var guard_ = 0
                while date <= end && guard_ < 800 {
                    if TDRecurrence.occursOn(rrule: r.rrule, seriesStart: r.start, date: date) {
                        try d.execute(sql: """
                            INSERT OR IGNORE INTO scheduled_txn
                                (id, created_at, updated_at, rule_id, occurrence_date, due_date, status, dirty)
                            VALUES (?, ?, ?, ?, ?, ?, 'due', 1)
                            """, arguments: [UUID().uuidString, TandemDatabase.now(),
                                             TandemDatabase.now(), r.id, date.iso, date.iso])
                    }
                    date = date.addDays(1); guard_ += 1
                }
            }
        }
    }

    /// Create a recurring rule from capture ("netflix R199 monthly") and
    /// immediately materialize its occurrences into Upcoming.
    func addRecurringRule(id: String, name: String, type: TDTxType, amountMinor: Int64,
                          categoryID: String?, accountID: String,
                          rrule: String, seriesStart: TLocalDate) {
        try? db.write { d in
            try d.execute(sql: """
                INSERT INTO recurring_rule (id, created_at, updated_at, name, type, amount_minor,
                                            category_id, account_id, payee, rrule, series_start, autopost, paused, dirty)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, 0, 1)
                """, arguments: [id, TandemDatabase.now(), TandemDatabase.now(), name,
                                 type.rawValue, amountMinor, categoryID, accountID,
                                 name, rrule, seriesStart.iso])
        }
        materializeRecurrences(today: .today())
    }

    // MARK: recurring rules — manager list, pause/resume, delete

    struct TDRecurringRule: Identifiable, Equatable {
        let id, name, type, rrule: String
        let amountMinor: Int64
        let seriesStart: TLocalDate
        let paused: Bool
        let autopost: Bool
        let nextDue: TLocalDate?
    }

    /// All live rules (paused included) with the next unpaid occurrence.
    func loadRules() -> [TDRecurringRule] {
        materializeRecurrences(today: .today())
        return (try? db.read { d in
            try Row.fetchAll(d, sql: """
                SELECT r.*,
                  (SELECT MIN(s.due_date) FROM scheduled_txn s
                    WHERE s.rule_id = r.id AND s.deleted_at IS NULL AND s.status = 'due') AS next_due
                FROM recurring_rule r WHERE r.deleted_at IS NULL ORDER BY r.name
                """).compactMap { r -> TDRecurringRule? in
                    guard let s = TLocalDate(iso: r["series_start"]) else { return nil }
                    let iso: String? = r["next_due"]
                    return TDRecurringRule(id: r["id"], name: r["name"], type: r["type"],
                        rrule: r["rrule"], amountMinor: r["amount_minor"], seriesStart: s,
                        paused: (r["paused"] as Int) != 0, autopost: (r["autopost"] as Int) != 0,
                        nextDue: iso.flatMap { TLocalDate(iso: $0) })
                }
        }) ?? []
    }

    func setRulePaused(id: String, _ paused: Bool) throws {
        try db.write { d in
            try d.execute(sql: "UPDATE recurring_rule SET paused = ?, updated_at = ?, dirty = 1 WHERE id = ?",
                          arguments: [paused ? 1 : 0, TandemDatabase.now(), id])
        }
    }

    /// Soft-delete the rule and its unpaid scheduled occurrences.
    func deleteRule(id: String) throws {
        let now = TandemDatabase.now()
        try db.write { d in
            try d.execute(sql: "UPDATE recurring_rule SET deleted_at = ?, updated_at = ?, dirty = 1 WHERE id = ?",
                          arguments: [now, now, id])
            try d.execute(sql: "UPDATE scheduled_txn SET deleted_at = ?, updated_at = ?, dirty = 1 WHERE rule_id = ?",
                          arguments: [now, now, id])
        }
    }

    func load() -> TDDemoData {
        materializeRecurrences(today: .today())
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
                SELECT s.*, r.name AS rule_name, r.amount_minor, r.category_id, r.account_id, r.type AS rule_type
                FROM scheduled_txn s JOIN recurring_rule r ON r.id = s.rule_id
                WHERE s.deleted_at IS NULL AND s.status = 'due' ORDER BY s.due_date
                """).compactMap(scheduledFrom)
        }) ?? []
        return d
    }

    // MARK: payee memory — every manual categorize teaches payee → category.
    // Last choice wins + a hit count; reviewed/reset from Settings.

    private func normPayee(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// Learned category for a payee, nil if unknown.
    func payeeCategory(_ payee: String) -> String? {
        let p = normPayee(payee)
        guard !p.isEmpty else { return nil }
        return try? db.read { d in
            try String.fetchOne(d, sql: """
                SELECT category_id FROM payee_memory
                WHERE payee = ? AND deleted_at IS NULL
                ORDER BY last_used DESC LIMIT 1
                """, arguments: [p])
        }
    }

    /// Record a manual categorize (called by every txn write that has a real
    /// category — uncategorised doesn't count as a choice).
    func rememberPayee(_ payee: String, categoryID: String?) {
        let p = normPayee(payee)
        guard !p.isEmpty, let cat = categoryID, !cat.hasSuffix(".cat.uncategorised") else { return }
        try? db.write { d in
            if let row = try Row.fetchOne(d, sql: "SELECT id, count FROM payee_memory WHERE payee = ? AND deleted_at IS NULL", arguments: [p]) {
                try d.execute(sql: """
                    UPDATE payee_memory SET category_id = ?, count = ?, last_used = ?, updated_at = ?, dirty = 1
                    WHERE id = ?
                    """, arguments: [cat, (row["count"] as Int) + 1,
                                     Int64(Date().timeIntervalSince1970), TandemDatabase.now(), row["id"] as String])
            } else {
                try d.execute(sql: """
                    INSERT INTO payee_memory (id, created_at, updated_at, payee, category_id, count, last_used, dirty)
                    VALUES (?, ?, ?, ?, ?, 1, ?, 1)
                    """, arguments: [UUID().uuidString, TandemDatabase.now(), TandemDatabase.now(),
                                     p, cat, Int64(Date().timeIntervalSince1970)])
            }
        }
    }

    func learnedPayees() -> [(id: String, payee: String, categoryID: String, count: Int)] {
        (try? db.read { d in
            try Row.fetchAll(d, sql: "SELECT id, payee, category_id, count FROM payee_memory WHERE deleted_at IS NULL ORDER BY last_used DESC")
        })?.map { (id: $0["id"], payee: $0["payee"], categoryID: $0["category_id"], count: $0["count"]) } ?? []
    }

    // MARK: mutations

    func saveTxn(_ t: TDTransaction) {
        try? db.write { d in
            try d.execute(sql: "DELETE FROM txn WHERE id = ?", arguments: [t.id])
            try insertTxn(t, d)
        }
        rememberPayee(t.payee, categoryID: t.categoryID)
    }

    @discardableResult
    func softDelete(_ table: String, id: String) -> Bool {
        do {
            try db.write { d in
                try d.execute(sql: "UPDATE \(table) SET deleted_at = ?, updated_at = ?, dirty = 1 WHERE id = ?",
                              arguments: [TandemDatabase.now(), TandemDatabase.now(), id])
            }
            return true
        } catch { return false }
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
        rememberPayee(txn.payee, categoryID: txn.categoryID)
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
        let t: TDTxType = (r["rule_type"] as String?) == "income" ? .income : .expense
        return TDUpcoming(id: r["id"], name: r["rule_name"], date: due,
                          amountMinor: r["amount_minor"], categoryID: r["category_id"],
                          accountID: r["account_id"], type: t)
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

import Foundation
import GRDB

/// The app's GRDB database in the PRIVATE container (App Groups are dead under
/// free signing — 01-architecture §3.4). Migration 1 creates the full schema for
/// all modules so sync payloads are stable (roadmap M2).
final class TandemDatabase {
    let dbQueue: DatabaseQueue

    init() throws {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let url = dir.appendingPathComponent("tandem.sqlite")
        dbQueue = try DatabaseQueue(path: url.path)
        try Self.migrator.migrate(dbQueue)
    }

    /// Millisecond timestamps for created/updated/deleted.
    static func now() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    private static let migrator: DatabaseMigrator = {
        var m = DatabaseMigrator()
        m.registerMigration("v1") { db in
            // sync columns on every synced table (01-architecture §6.9)
            func syncCols(_ t: TableDefinition) {
                t.column("id", .text).primaryKey()
                t.column("created_at", .integer).notNull()
                t.column("updated_at", .integer).notNull()
                t.column("deleted_at", .integer)
                t.column("rev", .integer).notNull().defaults(to: 0)
                t.column("dirty", .integer).notNull().defaults(to: 1)
            }

            // ---- local-only bookkeeping ----
            try db.create(table: "kv") { t in
                t.column("key", .text).primaryKey()
                t.column("value", .text)
            }

            // ---- Money (03-finance §9) ----
            try db.create(table: "account") { t in
                syncCols(t)
                t.column("name", .text).notNull()
                t.column("type", .text).notNull()
                t.column("currency", .text).notNull().defaults(to: "ZAR")
                t.column("opening_balance_minor", .integer).notNull().defaults(to: 0)
                t.column("color", .text)
                t.column("icon", .text)
                t.column("include_in_net", .integer).notNull().defaults(to: 1)
                t.column("is_default", .integer).notNull().defaults(to: 0)
                t.column("archived", .integer).notNull().defaults(to: 0)
                t.column("sort_order", .double).notNull().defaults(to: 0)
            }
            try db.create(table: "category") { t in
                syncCols(t)
                t.column("name", .text).notNull()
                t.column("kind", .text).notNull()
                t.column("parent_id", .text)
                t.column("icon", .text)
                t.column("color", .text)
                t.column("rollover_mode", .text).notNull().defaults(to: "none")
                t.column("is_system", .integer).notNull().defaults(to: 0)
                t.column("archived", .integer).notNull().defaults(to: 0)
                t.column("sort_order", .double).notNull().defaults(to: 0)
            }
            try db.create(table: "txn") { t in
                syncCols(t)
                t.column("type", .text).notNull()
                t.column("amount_minor", .integer).notNull()
                t.column("currency", .text).notNull().defaults(to: "ZAR")
                t.column("date", .text).notNull()
                t.column("time", .text)
                t.column("category_id", .text)
                t.column("account_id", .text).notNull()
                t.column("to_account_id", .text)
                t.column("payee", .text).notNull().defaults(to: "")
                t.column("notes", .text).notNull().defaults(to: "")
                t.column("tags", .text).notNull().defaults(to: "[]")
                t.column("source", .text).notNull().defaults(to: "manual")
                t.column("rule_id", .text)
                t.column("carry_next", .integer).notNull().defaults(to: 0)
            }
            try db.create(index: "txn_date", on: "txn", columns: ["date"])
            try db.create(index: "txn_cat_date", on: "txn", columns: ["category_id", "date"])
            try db.create(index: "txn_acc_date", on: "txn", columns: ["account_id", "date"])
            try db.create(table: "budget") { t in
                syncCols(t)
                t.column("category_id", .text).notNull()
                t.column("period", .text).notNull()
                t.column("limit_minor", .integer).notNull()
                t.column("repeats", .integer).notNull().defaults(to: 1)
                t.column("notes", .text).notNull().defaults(to: "")
                t.uniqueKey(["category_id", "period"])
            }
            try db.create(table: "recurring_rule") { t in
                syncCols(t)
                t.column("name", .text).notNull()
                t.column("type", .text).notNull()
                t.column("amount_minor", .integer).notNull()
                t.column("category_id", .text)
                t.column("account_id", .text).notNull()
                t.column("to_account_id", .text)
                t.column("payee", .text).notNull().defaults(to: "")
                t.column("notes", .text).notNull().defaults(to: "")
                t.column("rrule", .text).notNull()
                t.column("series_start", .text).notNull()
                t.column("autopost", .integer).notNull().defaults(to: 0)
                t.column("remind_days_before", .integer)
                t.column("paused", .integer).notNull().defaults(to: 0)
            }
            try db.create(table: "scheduled_txn") { t in
                syncCols(t)
                t.column("rule_id", .text).notNull()
                t.column("occurrence_date", .text).notNull()
                t.column("due_date", .text).notNull()
                t.column("status", .text).notNull().defaults(to: "due")
                t.column("txn_id", .text)
                t.uniqueKey(["rule_id", "occurrence_date"])
            }
            try db.create(table: "payee_memory") { t in
                syncCols(t)
                t.column("payee", .text).notNull()
                t.column("category_id", .text).notNull()
                t.column("count", .integer).notNull().defaults(to: 1)
                t.column("last_used", .integer).notNull()
            }
            try db.create(table: "tag") { t in
                syncCols(t)
                t.column("name", .text).notNull()
                t.column("color", .text)
            }

            // ---- Planner (04-planner §9) ----
            try db.create(table: "item") { t in
                syncCols(t)
                t.column("kind", .text).notNull()
                t.column("title", .text).notNull()
                t.column("notes", .text).notNull().defaults(to: "")
                t.column("project_id", .text)
                t.column("tags", .text).notNull().defaults(to: "[]")
                t.column("important", .integer).notNull().defaults(to: 0)
                t.column("urgent_override", .integer)
                t.column("delegated_to", .text)
                t.column("due_date", .text)
                t.column("scheduled_date", .text)
                t.column("start_time", .text)
                t.column("duration_min", .integer)
                t.column("estimate_min", .integer)
                t.column("all_day", .integer).notNull().defaults(to: 0)
                t.column("end_date", .text)
                t.column("tz", .text)
                t.column("location", .text)
                t.column("url", .text)
                t.column("color", .text)
                t.column("reminder_offset_min", .integer)
                t.column("rrule", .text)
                t.column("series_start", .text)
                t.column("series_id", .text)
                t.column("occurrence_date", .text)
                t.column("focus_project_id", .text)
                t.column("focus_task_id", .text)
                t.column("status", .text).notNull().defaults(to: "open")
                t.column("completed_at", .integer)
                t.column("sort_order", .double).notNull().defaults(to: 0)
                t.column("source", .text).notNull().defaults(to: "manual")
            }
            try db.create(index: "item_kind_sched", on: "item", columns: ["kind", "scheduled_date"])
            try db.create(index: "item_due", on: "item", columns: ["due_date"])
            try db.create(index: "item_series", on: "item", columns: ["series_id", "occurrence_date"])
            try db.create(index: "item_project", on: "item", columns: ["project_id"])
            try db.create(table: "subtask") { t in
                syncCols(t)
                t.column("item_id", .text).notNull()
                t.column("title", .text).notNull()
                t.column("done", .integer).notNull().defaults(to: 0)
                t.column("sort_order", .double).notNull().defaults(to: 0)
            }
            try db.create(table: "project") { t in
                syncCols(t)
                t.column("name", .text).notNull()
                t.column("color", .text)
                t.column("icon", .text)
                t.column("default_important", .integer).notNull().defaults(to: 0)
                t.column("archived", .integer).notNull().defaults(to: 0)
                t.column("sort_order", .double).notNull().defaults(to: 0)
            }
            try db.create(table: "routine") { t in
                syncCols(t)
                t.column("title", .text).notNull()
                t.column("start_time", .text)
                t.column("rrule", .text)
                t.column("series_start", .text)
                t.column("reminder", .integer).notNull().defaults(to: 0)
                t.column("color", .text)
                t.column("archived", .integer).notNull().defaults(to: 0)
            }
            try db.create(table: "routine_step") { t in
                syncCols(t)
                t.column("routine_id", .text).notNull()
                t.column("title", .text).notNull()
                t.column("duration_min", .integer)
                t.column("sort_order", .double).notNull().defaults(to: 0)
            }
            try db.create(table: "routine_log") { t in
                syncCols(t)
                t.column("routine_id", .text).notNull()
                t.column("date", .text).notNull()
                t.column("done_step_ids", .text).notNull().defaults(to: "[]")
                t.column("skipped", .integer).notNull().defaults(to: 0)
                t.column("moved_start_time", .text)
                t.uniqueKey(["routine_id", "date"])
            }
            try db.create(table: "external_event") { t in
                syncCols(t)
                t.column("title", .text).notNull()
                t.column("start", .integer).notNull()
                t.column("end", .integer).notNull()
                t.column("all_day", .integer).notNull().defaults(to: 0)
                t.column("calendar_title", .text)
                t.column("color", .text)
                t.column("source_device_id", .text)
            }

            // ---- Focus (05-focus §7) ----
            try db.create(table: "focus_session") { t in
                syncCols(t)
                t.column("item_id", .text)
                t.column("project_id", .text)
                t.column("title_snapshot", .text).notNull().defaults(to: "")
                t.column("budget_min", .integer).notNull()
                t.column("plan", .text).notNull().defaults(to: "[]")
                t.column("status", .text).notNull()
                t.column("started_at", .integer).notNull()
                t.column("ended_at", .integer)
                t.column("segment_index", .integer).notNull().defaults(to: 0)
                t.column("segment_started_at", .integer).notNull().defaults(to: 0)
                t.column("paused_at", .integer)
                t.column("accumulated_pause_sec", .integer).notNull().defaults(to: 0)
                t.column("rating", .text)
                t.column("device_id", .text)
            }
            try db.create(table: "focus_segment_log") { t in
                syncCols(t)
                t.column("session_id", .text).notNull()
                t.column("idx", .integer).notNull()
                t.column("type", .text).notNull()
                t.column("planned_sec", .integer).notNull()
                t.column("actual_sec", .integer)
                t.column("started_at", .integer)
                t.column("ended_at", .integer)
                t.column("pause_sec", .integer).notNull().defaults(to: 0)
                t.column("outcome", .text)
                t.column("item_id", .text)
                t.column("project_id", .text)
            }

            // ---- Train (06-gym §9) ----
            try db.create(table: "ladder") { t in
                syncCols(t)
                t.column("name", .text).notNull()
                t.column("area", .text).notNull()
                t.column("secondary_areas", .text).notNull().defaults(to: "[]")
                t.column("default_rung", .integer).notNull().defaults(to: 0)
                t.column("adaptive", .integer).notNull().defaults(to: 1)
                t.column("is_seed", .integer).notNull().defaults(to: 0)
                t.column("archived", .integer).notNull().defaults(to: 0)
                t.column("sort_order", .double).notNull().defaults(to: 0)
            }
            try db.create(table: "exercise") { t in
                syncCols(t)
                t.column("ladder_id", .text).notNull()
                t.column("rung", .integer).notNull().defaults(to: 0)
                t.column("name", .text).notNull()
                t.column("mode", .text).notNull().defaults(to: "reps")
                t.column("lo", .integer).notNull().defaults(to: 0)
                t.column("hi", .integer).notNull().defaults(to: 0)
                t.column("equipment", .text).notNull().defaults(to: "[]")
                t.column("cues", .text).notNull().defaults(to: "[]")
                t.column("glyph", .text)
            }
            try db.create(table: "ladder_state") { t in
                syncCols(t) // id == ladder_id
                t.column("rung", .integer).notNull().defaults(to: 0)
                t.column("sets", .integer).notNull().defaults(to: 3)
                t.column("target", .integer).notNull().defaults(to: 0)
                t.column("hi_bonus", .integer).notNull().defaults(to: 0)
                t.column("easy_streak", .integer).notNull().defaults(to: 0)
                t.column("struggle_streak", .integer).notNull().defaults(to: 0)
                t.column("top_streak", .integer).notNull().defaults(to: 0)
                t.column("last_performed", .text)
                t.column("locked", .integer).notNull().defaults(to: 0)
                t.column("suppress_until_sessions", .integer).notNull().defaults(to: 0)
            }
            try db.create(table: "workout_template") { t in
                syncCols(t)
                t.column("name", .text).notNull()
                t.column("archived", .integer).notNull().defaults(to: 0)
                t.column("sort_order", .double).notNull().defaults(to: 0)
            }
            try db.create(table: "template_slot") { t in
                syncCols(t)
                t.column("template_id", .text).notNull()
                t.column("ladder_id", .text)
                t.column("pinned_exercise_id", .text)
                t.column("sets", .integer)
                t.column("rest_sec", .integer).notNull().defaults(to: 90)
                t.column("sort_order", .double).notNull().defaults(to: 0)
            }
            try db.create(table: "program") { t in
                syncCols(t)
                t.column("name", .text).notNull()
                t.column("active", .integer).notNull().defaults(to: 0)
            }
            try db.create(table: "program_day") { t in
                syncCols(t)
                t.column("program_id", .text).notNull()
                t.column("weekday", .integer).notNull()
                t.column("template_id", .text)
                t.column("start_time", .text)
            }
            try db.create(table: "workout_session") { t in
                syncCols(t)
                t.column("date", .text).notNull()
                t.column("source", .text).notNull().defaults(to: "manual")
                t.column("template_id", .text)
                t.column("area", .text)
                t.column("title", .text).notNull().defaults(to: "")
                t.column("started_at", .integer).notNull()
                t.column("ended_at", .integer)
                t.column("status", .text).notNull().defaults(to: "in_progress")
                t.column("rating", .text)
                t.column("notes", .text).notNull().defaults(to: "")
                t.column("plan", .text).notNull().defaults(to: "[]")
            }
            try db.create(table: "session_exercise") { t in
                syncCols(t)
                t.column("session_id", .text).notNull()
                t.column("ladder_id", .text).notNull()
                t.column("exercise_id", .text).notNull()
                t.column("idx", .integer).notNull().defaults(to: 0)
                t.column("target", .integer).notNull().defaults(to: 0)
                t.column("sets_planned", .integer).notNull().defaults(to: 3)
                t.column("rating", .text)
                t.column("manual_swap", .text).notNull().defaults(to: "")
                t.column("decision", .text)
                t.column("decision_declined", .integer).notNull().defaults(to: 0)
            }
            try db.create(table: "set_log") { t in
                syncCols(t)
                t.column("session_exercise_id", .text).notNull()
                t.column("set_idx", .integer).notNull()
                t.column("target", .integer).notNull()
                t.column("actual", .integer).notNull()
                t.column("done_at", .integer).notNull()
            }
            try db.create(table: "program_day_log") { t in
                syncCols(t)
                t.column("program_id", .text).notNull()
                t.column("date", .text).notNull()
                t.column("status", .text).notNull()
                t.column("moved_time", .text)
                t.column("session_id", .text)
            }

            // ---- shared ----
            try db.create(table: "setting") { t in
                syncCols(t) // id == key
                t.column("value", .text)
            }
        }
        m.registerMigration("v2") { db in
            // bodyweight / tape measurements — synced (D31)
            try db.create(table: "measurement") { t in
                t.column("id", .text).primaryKey()
                t.column("created_at", .integer).notNull()
                t.column("updated_at", .integer).notNull()
                t.column("deleted_at", .integer)
                t.column("rev", .integer).notNull().defaults(to: 0)
                t.column("dirty", .integer).notNull().defaults(to: 1)
                t.column("kind", .text).notNull()
                t.column("value", .double).notNull()
                t.column("unit", .text).notNull().defaults(to: "kg")
                t.column("date", .text).notNull()
                t.column("notes", .text).notNull().defaults(to: "")
            }
            try db.create(index: "meas_kind_date", on: "measurement", columns: ["kind", "date"])
        }
        return m
    }()

    func read<T>(_ work: (Database) throws -> T) throws -> T {
        try dbQueue.read(work)
    }

    func write<T>(_ work: (Database) throws -> T) throws -> T {
        try dbQueue.write(work)
    }
}

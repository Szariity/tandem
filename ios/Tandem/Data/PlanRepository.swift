import Foundation
import GRDB
import TandemCore

/// GRDB-backed Plan persistence — items, projects (04-planner §9.1).
final class PlanRepository {
    let db: TandemDatabase

    init(db: TandemDatabase) { self.db = db }

    static func makeDefault() -> PlanRepository? {
        guard let db = try? TandemDatabase() else { return nil }
        let repo = PlanRepository(db: db)
        try? repo.seedIfNeeded()
        return repo
    }

    private func kv(_ key: String) throws -> String? {
        try db.read { d in try String.fetchOne(d, sql: "SELECT value FROM kv WHERE key = ?", arguments: [key]) }
    }

    private func setKV(_ key: String, _ value: String) throws {
        try db.write { d in
            try d.execute(sql: "INSERT INTO kv (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value", arguments: [key, value])
        }
    }

    func seedIfNeeded() throws {
        if try kv("plan_seeded") == "1" { return }
        let demo = TDPlanDemo.seed()
        try db.write { d in
            for p in demo.projects { try insertProject(p, d) }
            for i in demo.items { try insertItem(i, d) }
        }
        try setKV("plan_seeded", "1")
    }

    func resetDemo() throws {
        let demo = TDPlanDemo.seed()
        try db.write { d in
            for table in ["item", "project"] { try d.execute(sql: "DELETE FROM \(table)") }
            for p in demo.projects { try insertProject(p, d) }
            for i in demo.items { try insertItem(i, d) }
        }
    }

    /// Refresh ONLY demo-namespaced rows (id LIKE 'tandem.demo.%') with dates
    /// re-anchored to today — real items/projects are untouched.
    func refreshDemo() throws {
        let demo = TDPlanDemo.seed()
        try db.write { d in
            try d.execute(sql: "DELETE FROM item WHERE id LIKE 'tandem.demo.%'")
            for i in demo.items { try insertItem(i, d) }
        }
    }

    // MARK: load

    func load() -> TDPlanDemoData {
        var d = TDPlanDemoData()
        d.projects = (try? db.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM project WHERE deleted_at IS NULL ORDER BY sort_order")
                .map(projectFrom)
        }) ?? []
        d.items = (try? db.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM item WHERE deleted_at IS NULL ORDER BY sort_order")
                .map(itemFrom)
        }) ?? []
        return d
    }

    /// Imported calendar events (external_event, written by TDCalSync).
    func loadExternal() -> [TDExtEvent] {
        (try? db.read { db in
            try Row.fetchAll(db, sql: """
                SELECT id, title, start, end, all_day, calendar_title
                FROM external_event WHERE deleted_at IS NULL
                """).map { r in
                TDExtEvent(id: r["id"], title: r["title"], start: r["start"], end: r["end"],
                           allDay: (r["all_day"] as Int64) != 0,
                           calendarTitle: r["calendar_title"] ?? "Calendar")
            }
        }) ?? []
    }

    // MARK: mutations

    func saveItem(_ i: TDItem) {
        try? db.write { d in
            try d.execute(sql: "DELETE FROM item WHERE id = ?", arguments: [i.id])
            try insertItem(i, d)
        }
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

    // MARK: row mapping

    private func projectFrom(_ r: Row) -> TDProject {
        TDProject(id: r["id"], name: r["name"], color: r["color"] ?? "info",
                  icon: r["icon"] ?? "folder.fill",
                  defaultImportant: (r["default_important"] as Int) != 0,
                  sortOrder: r["sort_order"] ?? 0)
    }

    private func itemFrom(_ r: Row) -> TDItem {
        TDItem(id: r["id"], kind: TDItemKind(rawValue: r["kind"] as String) ?? .task,
               title: r["title"], notes: r["notes"] ?? "",
               projectID: r["project_id"], important: (r["important"] as Int) != 0,
               urgentOverride: (r["urgent_override"] as Int?).map { $0 != 0 },
               delegatedTo: r["delegated_to"],
               dueDate: (r["due_date"] as String?).flatMap(TLocalDate.init(iso:)),
               scheduledDate: (r["scheduled_date"] as String?).flatMap(TLocalDate.init(iso:)),
               startTime: r["start_time"], durationMin: r["duration_min"],
               estimateMin: r["estimate_min"], allDay: (r["all_day"] as Int) != 0,
               endDate: (r["end_date"] as String?).flatMap(TLocalDate.init(iso:)),
               location: r["location"],
               color: r["color"], reminderOffsetMin: r["reminder_offset_min"],
               rrule: r["rrule"],
               seriesStart: (r["series_start"] as String?).flatMap(TLocalDate.init(iso:)),
               seriesID: r["series_id"],
               occurrenceDate: (r["occurrence_date"] as String?).flatMap(TLocalDate.init(iso:)),
               focusProjectID: r["focus_project_id"], focusTaskID: r["focus_task_id"],
               status: r["status"] ?? "open", sortOrder: r["sort_order"] ?? 0,
               source: r["source"] ?? "manual")
    }

    // MARK: inserts (inside write transaction)

    private func insertProject(_ p: TDProject, _ d: Database) throws {
        try d.execute(sql: """
            INSERT INTO project (id, created_at, updated_at, name, color, icon, default_important, sort_order)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [p.id, TandemDatabase.now(), TandemDatabase.now(), p.name,
                             p.color, p.icon, p.defaultImportant ? 1 : 0, p.sortOrder])
    }

    private func insertItem(_ i: TDItem, _ d: Database) throws {
        try d.execute(sql: """
            INSERT INTO item (id, created_at, updated_at, kind, title, notes, project_id,
                important, urgent_override, delegated_to, due_date, scheduled_date, start_time,
                duration_min, estimate_min, all_day, end_date, location, color, reminder_offset_min,
                rrule, series_start, series_id, occurrence_date, focus_project_id, focus_task_id, status, sort_order, source)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [i.id, TandemDatabase.now(), TandemDatabase.now(), i.kind.rawValue,
                             i.title, i.notes, i.projectID, i.important ? 1 : 0,
                             i.urgentOverride.map { $0 ? 1 : 0 }, i.delegatedTo,
                             i.dueDate?.iso, i.scheduledDate?.iso, i.startTime,
                             i.durationMin, i.estimateMin, i.allDay ? 1 : 0, i.endDate?.iso,
                             i.location, i.color, i.reminderOffsetMin, i.rrule, i.seriesStart?.iso,
                             i.seriesID, i.occurrenceDate?.iso, i.focusProjectID, i.focusTaskID, i.status,
                             i.sortOrder, i.source])
    }
}

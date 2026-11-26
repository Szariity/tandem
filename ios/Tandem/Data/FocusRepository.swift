import Foundation
import GRDB
import TandemCore

/// focus_session / focus_segment_log rows (05 §7) + stats queries.
final class FocusRepository {
    let db: TandemDatabase
    init(db: TandemDatabase) { self.db = db }
    static func makeDefault() -> FocusRepository? {
        guard let db = try? TandemDatabase() else { return nil }
        return FocusRepository(db: db)
    }

    struct DayStat { let date: TLocalDate; let focusSec: Int; let sessions: Int }

    /// Insert-or-update the running/completed session row (state is fully in the row, FOC-5).
    func saveSession(id: String, itemID: String?, projectID: String?, title: String,
                     budgetMin: Int, plan: [TDSegment], status: String,
                     startedAt: Int64, endedAt: Int64?, segmentIndex: Int,
                     segmentStartedAt: Int64, pausedAt: Int64?, accumulatedPauseSec: Int,
                     rating: String? = nil) {
        let planJSON = (try? JSONEncoder().encode(plan)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        try? db.write { d in
            try d.execute(sql: """
                INSERT OR REPLACE INTO focus_session
                (id, created_at, updated_at, item_id, project_id, title_snapshot, budget_min, plan,
                 status, started_at, ended_at, segment_index, segment_started_at, paused_at,
                 accumulated_pause_sec, rating, dirty)
                VALUES (?, COALESCE((SELECT created_at FROM focus_session WHERE id = ?), ?), ?,
                        ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1)
                """, arguments: [id, id, TandemDatabase.now(), TandemDatabase.now(),
                                 itemID, projectID, title, budgetMin, planJSON, status,
                                 startedAt, endedAt, segmentIndex, segmentStartedAt, pausedAt,
                                 accumulatedPauseSec, rating])
        }
    }

    func logSegment(sessionID: String, idx: Int, type: String, plannedSec: Int, actualSec: Int,
                    startedAt: Int64, endedAt: Int64, pauseSec: Int, outcome: String,
                    itemID: String?, projectID: String?) {
        try? db.write { d in
            try d.execute(sql: """
                INSERT INTO focus_segment_log
                (id, created_at, updated_at, session_id, idx, type, planned_sec, actual_sec,
                 started_at, ended_at, pause_sec, outcome, item_id, project_id, dirty)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1)
                """, arguments: [UUID().uuidString, TandemDatabase.now(), TandemDatabase.now(),
                                 sessionID, idx, type, plannedSec, actualSec, startedAt, endedAt,
                                 pauseSec, outcome, itemID, projectID])
        }
    }

    /// Actual focus seconds + session count per day, last `days` days.
    func stats(days: Int) -> [DayStat] {
        let since = TLocalDate.today().addDays(-(days - 1)).iso
        let rows = (try? db.read { d in
            try Row.fetchAll(d, sql: """
                SELECT strftime('%Y-%m-%d', s.started_at, 'unixepoch', 'localtime') AS day,
                       COALESCE(SUM(l.actual_sec), 0) AS sec, COUNT(DISTINCT s.id) AS n
                FROM focus_session s
                LEFT JOIN focus_segment_log l ON l.session_id = s.id AND l.type = 'focus'
                WHERE s.deleted_at IS NULL AND s.status != 'running' AND day >= ?
                GROUP BY day ORDER BY day
                """, arguments: [since])
        }) ?? []
        return rows.compactMap { r in
            guard let day = TLocalDate(iso: r["day"] ?? "") else { return nil }
            return DayStat(date: day, focusSec: r["sec"] ?? 0, sessions: r["n"] ?? 0)
        }
    }

    func recentSessions(_ limit: Int = 5) -> [(id: String, title: String, sec: Int, rating: String?)] {
        (try? db.read { d in
            try Row.fetchAll(d, sql: """
                SELECT s.id, s.title_snapshot AS title,
                       COALESCE(SUM(l.actual_sec), 0) AS sec, s.rating
                FROM focus_session s
                LEFT JOIN focus_segment_log l ON l.session_id = s.id AND l.type = 'focus'
                WHERE s.deleted_at IS NULL AND s.status != 'running'
                GROUP BY s.id ORDER BY s.started_at DESC LIMIT ?
                """, arguments: [limit]).map { r in
                    (id: r["id"] as String, title: r["title"] as String,
                     sec: r["sec"] as Int, rating: r["rating"] as String?)
                }
        }) ?? []
    }

    var profile: TDFocusProfile {
        get {
            ((try? db.read { d in
                try String.fetchOne(d, sql: "SELECT value FROM kv WHERE key = 'focus_profile'")
            }) ?? nil).flatMap { s in
                s.data(using: .utf8).flatMap { try? JSONDecoder().decode(TDFocusProfile.self, from: $0) }
            } ?? TDFocusProfile()
        }
        set {
            if let data = try? JSONEncoder().encode(newValue), let s = String(data: data, encoding: .utf8) {
                try? db.write { d in
                    try d.execute(sql: "INSERT INTO kv (key, value) VALUES ('focus_profile', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                                  arguments: [s])
                }
            }
        }
    }
}

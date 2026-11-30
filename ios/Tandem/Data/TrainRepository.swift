import Foundation
import GRDB
import TandemCore

/// GRDB-backed Train persistence — ladders, states, templates, program, sessions (06 §9).
final class TrainRepository {
    let db: TandemDatabase
    init(db: TandemDatabase) { self.db = db }

    static func makeDefault() -> TrainRepository? {
        guard let db = try? TandemDatabase() else { return nil }
        let r = TrainRepository(db: db)
        try? r.seedIfNeeded()
        try? r.topUpSeed()
        return r
    }

    private func kv(_ key: String) -> String? {
        try? db.read { d in try String.fetchOne(d, sql: "SELECT value FROM kv WHERE key = ?", arguments: [key]) }
    }
    private func setKV(_ key: String, _ value: String) {
        try? db.write { d in
            try d.execute(sql: "INSERT INTO kv (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value", arguments: [key, value])
        }
    }

    var equipment: Set<String> {
        get {
            guard let s = kv("gym_equipment"), let data = s.data(using: .utf8),
                  let arr = try? JSONDecoder().decode([String].self, from: data) else { return TDGymData.defaultEquipment }
            return Set(arr)
        }
        set {
            if let d = try? JSONEncoder().encode(Array(newValue)), let s = String(data: d, encoding: .utf8) {
                setKV("gym_equipment", s)
            }
        }
    }

    // MARK: seed

    func seedIfNeeded() throws {
        if kv("gym_seeded") == "1" { return }
        let g = TDGymSeed.seed()
        try db.write { d in
            for l in g.ladders {
                let sec = try? JSONEncoder().encode(l.secondaryAreas.map(\.rawValue))
                try d.execute(sql: """
                    INSERT INTO ladder (id, created_at, updated_at, name, area, secondary_areas, default_rung, adaptive, is_seed, archived, sort_order)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1, 0, ?)
                    """, arguments: [l.id, TandemDatabase.now(), TandemDatabase.now(), l.name, l.area.rawValue,
                                     String(data: sec ?? Data(), encoding: .utf8) ?? "[]",
                                     l.defaultRung, l.area == .mobility ? 0 : 1, l.sortOrder])
                // initial state at default rung
                try d.execute(sql: """
                    INSERT OR IGNORE INTO ladder_state (id, created_at, updated_at, rung, sets, target, hi_bonus, easy_streak, struggle_streak, top_streak, locked, suppress_until_sessions)
                    VALUES (?, ?, ?, ?, 3, 0, 0, 0, 0, 0, 0, 0)
                    """, arguments: [l.id, TandemDatabase.now(), TandemDatabase.now(), l.defaultRung])
            }
            for e in g.exercises {
                let eq = try? JSONEncoder().encode(e.equipment)
                let cues = try? JSONEncoder().encode(e.cues)
                try d.execute(sql: """
                    INSERT INTO exercise (id, created_at, updated_at, ladder_id, rung, name, mode, lo, hi, equipment, cues, glyph)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'figure.strengthtraining.traditional')
                    """, arguments: [e.id, TandemDatabase.now(), TandemDatabase.now(), e.ladderID, e.rung, e.name,
                                     e.mode.rawValue, e.lo, e.hi,
                                     String(data: eq ?? Data(), encoding: .utf8) ?? "[]",
                                     String(data: cues ?? Data(), encoding: .utf8) ?? "[]"])
            }
            // templates + slots
            for t in g.templates {
                let tid = TDGymSeed.ns + ".tpl." + t.name.lowercased().replacingOccurrences(of: " ", with: "-").replacingOccurrences(of: "&", with: "")
                try d.execute(sql: "INSERT INTO workout_template (id, created_at, updated_at, name, archived, sort_order) VALUES (?, ?, ?, ?, 0, ?)",
                              arguments: [tid, TandemDatabase.now(), TandemDatabase.now(), t.name, g.templates.firstIndex(where: { $0.name == t.name }) ?? 0])
                for (i, lname) in t.ladders.enumerated() {
                    guard let lid = g.ladders.first(where: { $0.name == lname })?.id else { continue }
                    try d.execute(sql: "INSERT INTO template_slot (id, created_at, updated_at, template_id, ladder_id, sets, rest_sec, sort_order) VALUES (?, ?, ?, ?, ?, NULL, 75, ?)",
                                  arguments: [UUID().uuidString, TandemDatabase.now(), TandemDatabase.now(), tid, lid, i])
                }
            }
            // program
            let pid = TDGymSeed.ns + ".prog.main"
            try d.execute(sql: "INSERT INTO program (id, created_at, updated_at, name, active) VALUES (?, ?, ?, 'My program', 1)",
                          arguments: [pid, TandemDatabase.now(), TandemDatabase.now()])
            for day in g.program {
                let tid = day.template.map { TDGymSeed.ns + ".tpl." + $0.lowercased().replacingOccurrences(of: " ", with: "-").replacingOccurrences(of: "&", with: "") }
                try d.execute(sql: "INSERT INTO program_day (id, created_at, updated_at, program_id, weekday, template_id, start_time) VALUES (?, ?, ?, ?, ?, ?, ?)",
                              arguments: [UUID().uuidString, TandemDatabase.now(), TandemDatabase.now(), pid, day.day, tid, day.time])
            }
            // init targets: each state target = rung lo
            try d.execute(sql: "UPDATE ladder_state SET target = (SELECT lo FROM exercise WHERE exercise.ladder_id = ladder_state.id AND exercise.rung = ladder_state.rung)")
        }
        setKV("gym_seeded", "1")
    }

    /// Adds seed ladders that shipped after this install was first seeded. Idempotent:
    /// only ladders whose ID is missing are inserted, so user progress is never touched.
    func topUpSeed() throws {
        let g = TDGymSeed.seed()
        let have = Set((try? db.read { d in try String.fetchAll(d, sql: "SELECT id FROM ladder") }) ?? [])
        let missing = g.ladders.filter { !have.contains($0.id) }
        guard !missing.isEmpty else { return }
        try db.write { d in
            let now = TandemDatabase.now()
            for l in missing {
                let rungs = g.exercises.filter { $0.ladderID == l.id }
                let sec = try? JSONEncoder().encode(l.secondaryAreas.map(\.rawValue))
                try d.execute(sql: """
                    INSERT INTO ladder (id, created_at, updated_at, name, area, secondary_areas, default_rung, adaptive, is_seed, archived, sort_order)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1, 0, ?)
                    """, arguments: [l.id, now, now, l.name, l.area.rawValue,
                                     String(data: sec ?? Data(), encoding: .utf8) ?? "[]",
                                     l.defaultRung, l.area == .mobility ? 0 : 1, l.sortOrder])
                let lo = rungs.first(where: { $0.rung == l.defaultRung })?.lo ?? 8
                try d.execute(sql: """
                    INSERT OR IGNORE INTO ladder_state (id, created_at, updated_at, rung, sets, target, hi_bonus, easy_streak, struggle_streak, top_streak, locked, suppress_until_sessions)
                    VALUES (?, ?, ?, ?, 3, ?, 0, 0, 0, 0, 0, 0)
                    """, arguments: [l.id, now, now, l.defaultRung, lo])
                for e in rungs {
                    let eq = try? JSONEncoder().encode(e.equipment)
                    let cues = try? JSONEncoder().encode(e.cues)
                    try d.execute(sql: """
                        INSERT OR IGNORE INTO exercise (id, created_at, updated_at, ladder_id, rung, name, mode, lo, hi, equipment, cues, glyph)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'figure.strengthtraining.traditional')
                        """, arguments: [e.id, now, now, e.ladderID, e.rung, e.name, e.mode.rawValue, e.lo, e.hi,
                                         String(data: eq ?? Data(), encoding: .utf8) ?? "[]",
                                         String(data: cues ?? Data(), encoding: .utf8) ?? "[]"])
                }
            }
        }
    }

    // MARK: load

    struct GymState {
        var ladders: [TDLadder] = []
        var exercises: [TDExercise] = []
        var states: [String: TDLadderState] = [:]
        var templates: [(id: String, name: String, slots: [(ladderID: String?, pinnedID: String?, sets: Int?, restSec: Int)])] = []
        var programDays: [(weekday: Int, templateID: String?, startTime: String?)] = []
    }

    func load() -> GymState {
        var g = GymState()
        g.ladders = (try? db.read { d in
            try Row.fetchAll(d, sql: "SELECT * FROM ladder WHERE deleted_at IS NULL AND archived = 0 ORDER BY sort_order").map { r in
                let sec: [TDArea] = ((r["secondary_areas"] as String?).flatMap { s in
                    (try? JSONDecoder().decode([String].self, from: Data(s.utf8)))
                } ?? []).compactMap(TDArea.init(rawValue:))
                return TDLadder(id: r["id"], name: r["name"], area: TDArea(rawValue: r["area"] as String) ?? .core,
                                secondaryAreas: sec, defaultRung: r["default_rung"], sortOrder: r["sort_order"], isSeed: (r["is_seed"] as Int) != 0)
            }
        }) ?? []
        g.exercises = (try? db.read { d in
            try Row.fetchAll(d, sql: "SELECT * FROM exercise WHERE deleted_at IS NULL ORDER BY ladder_id, rung").map { r in
                TDExercise(id: r["id"], ladderID: r["ladder_id"], rung: r["rung"], name: r["name"],
                           mode: TDMode(rawValue: r["mode"] as String) ?? .reps,
                           lo: r["lo"], hi: r["hi"],
                           equipment: (r["equipment"] as String?).flatMap { s in (try? JSONDecoder().decode([String].self, from: Data(s.utf8))) } ?? [],
                           cues: (r["cues"] as String?).flatMap { s in (try? JSONDecoder().decode([String].self, from: Data(s.utf8))) } ?? [])
            }
        }) ?? []
        g.states = (try? db.read { d in
            try Row.fetchAll(d, sql: "SELECT * FROM ladder_state").map { r in
                TDLadderState(ladderID: r["id"], rung: r["rung"], sets: r["sets"], target: r["target"],
                              hiBonus: r["hi_bonus"], easyStreak: r["easy_streak"],
                              struggleStreak: r["struggle_streak"], topStreak: r["top_streak"],
                              lastPerformed: (r["last_performed"] as String?).flatMap(TLocalDate.init(iso:)),
                              locked: (r["locked"] as Int) != 0, suppressUntil: r["suppress_until_sessions"])
            }
        })?.reduce(into: [:]) { $0[$1.ladderID] = $1 } ?? [:]
        g.templates = (try? db.read { d in
            try Row.fetchAll(d, sql: "SELECT * FROM workout_template WHERE deleted_at IS NULL AND archived = 0 ORDER BY sort_order").map { r in
                let tid: String = r["id"]
                let slots = (try? Row.fetchAll(d, sql: "SELECT * FROM template_slot WHERE template_id = ? AND deleted_at IS NULL ORDER BY sort_order", arguments: [tid])) ?? []
                return (id: tid, name: r["name"] as String,
                        slots: slots.map { s in (ladderID: s["ladder_id"] as String?, pinnedID: s["pinned_exercise_id"] as String?, sets: s["sets"] as Int?, restSec: s["rest_sec"] as Int? ?? 75) })
            }
        }) ?? []
        g.programDays = (try? db.read { d in
            try Row.fetchAll(d, sql: "SELECT * FROM program_day pd JOIN program p ON p.id = pd.program_id WHERE p.active = 1 ORDER BY weekday").map { r in
                (weekday: r["weekday"] as Int, templateID: r["template_id"] as String?, startTime: r["start_time"] as String?)
            }
        }) ?? []
        return g
    }

    // MARK: mutations

    func saveState(_ s: TDLadderState) {
        try? db.write { d in
            try d.execute(sql: """
                INSERT OR REPLACE INTO ladder_state (id, created_at, updated_at, rung, sets, target, hi_bonus,
                    easy_streak, struggle_streak, top_streak, last_performed, locked, suppress_until_sessions, dirty)
                VALUES (?, COALESCE((SELECT created_at FROM ladder_state WHERE id = ?), ?), ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1)
                """, arguments: [s.ladderID, s.ladderID, TandemDatabase.now(), TandemDatabase.now(), s.rung,
                                 s.sets, s.target, s.hiBonus, s.easyStreak, s.struggleStreak, s.topStreak,
                                 s.lastPerformed?.iso, s.locked ? 1 : 0, s.suppressUntil])
        }
    }

    func saveSession(id: String, date: TLocalDate, source: String, templateID: String?, title: String,
                     startedAt: Int64, endedAt: Int64?, status: String, rating: String?, notes: String?, planJSON: String) {
        try? db.write { d in
            try d.execute(sql: """
                INSERT OR REPLACE INTO workout_session (id, created_at, updated_at, date, source, template_id, title,
                    started_at, ended_at, status, rating, notes, plan, dirty)
                VALUES (?, COALESCE((SELECT created_at FROM workout_session WHERE id = ?), ?), ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1)
                """, arguments: [id, id, TandemDatabase.now(), TandemDatabase.now(), date.iso, source, templateID,
                                 title, startedAt, endedAt, status, rating, notes, planJSON])
        }
    }

    func logSet(id: String, sessionExerciseID: String, setIdx: Int, target: Int, actual: Int, doneAt: Int64) {
        try? db.write { d in
            try d.execute(sql: """
                INSERT INTO set_log (id, created_at, updated_at, session_exercise_id, set_idx, target, actual, done_at, dirty)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1)
                """, arguments: [id, TandemDatabase.now(), TandemDatabase.now(), sessionExerciseID, setIdx, target, actual, doneAt])
        }
    }

    func saveSessionExercise(id: String, sessionID: String, ladderID: String, exerciseID: String, idx: Int,
                             target: Int, setsPlanned: Int, rating: String?, manualSwap: String,
                             decisionJSON: String?, declined: Bool) {
        try? db.write { d in
            try d.execute(sql: """
                INSERT OR REPLACE INTO session_exercise (id, created_at, updated_at, session_id, ladder_id, exercise_id,
                    idx, target, sets_planned, rating, manual_swap, decision, decision_declined, dirty)
                VALUES (?, COALESCE((SELECT created_at FROM session_exercise WHERE id = ?), ?), ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1)
                """, arguments: [id, id, TandemDatabase.now(), TandemDatabase.now(), sessionID, ladderID,
                                 exerciseID, idx, target, setsPlanned, rating, manualSwap, decisionJSON, declined ? 1 : 0])
        }
    }

    /// Actuals from the exercise's most recent completed session — "Last: 12, 12, 10".
    func lastSets(exerciseID: String) -> [Int] {
        guard let seID: String = try? db.read({ d in
            try String.fetchOne(d, sql: """
                SELECT se.id FROM session_exercise se
                JOIN workout_session ws ON ws.id = se.session_id
                WHERE se.exercise_id = ? AND ws.status = 'completed'
                ORDER BY ws.date DESC, ws.started_at DESC LIMIT 1
                """, arguments: [exerciseID])
        }) else { return [] }
        return (try? db.read { d in
            try Int.fetchAll(d, sql: "SELECT actual FROM set_log WHERE session_exercise_id = ? ORDER BY set_idx",
                             arguments: [seID])
        }) ?? []
    }

    /// Best actual ever logged for this exercise in a completed session (PR check).
    func bestSet(exerciseID: String) -> Int? {
        try? db.read { d in
            try Int.fetchOne(d, sql: """
                SELECT MAX(sl.actual) FROM set_log sl
                JOIN session_exercise se ON se.id = sl.session_exercise_id
                JOIN workout_session ws ON ws.id = se.session_id
                WHERE se.exercise_id = ? AND ws.status = 'completed'
                """, arguments: [exerciseID])
        }
    }

    struct SessionRow { let id, title, source: String; let date: TLocalDate; let minutes: Int; let status: String }

    func recentSessions(_ limit: Int = 5) -> [SessionRow] {
        (try? db.read { d in
            try Row.fetchAll(d, sql: """
                SELECT id, title, source, date, started_at, ended_at, status
                FROM workout_session WHERE deleted_at IS NULL AND status = 'completed'
                ORDER BY date DESC, started_at DESC LIMIT ?
                """, arguments: [limit])
        })?.compactMap { r in
            guard let date = TLocalDate(iso: r["date"]) else { return nil }
            let mins = max(1, Int(((r["ended_at"] as Int64? ?? 0) - (r["started_at"] as Int64? ?? 0)) / 60))
            return SessionRow(id: r["id"], title: r["title"], source: r["source"],
                              date: date, minutes: mins, status: r["status"])
        } ?? []
    }
}

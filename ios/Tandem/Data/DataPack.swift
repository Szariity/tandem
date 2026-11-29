import Foundation
import GRDB

/// Full-database export/import as one JSON pack:
///   {version, exported_at, tables: {name: [ {col: value, …}, … ]}}
/// Imported rows land with dirty=1 — the next sync cycle pushes them, so an
/// import on one device propagates to every linked device.
enum DataPack {
    static let version = 1

    /// Same whitelist as SyncEngine — the replicated tables only (kv stays local).
    static let tables = [
        "account", "category", "txn", "budget", "recurring_rule", "scheduled_txn",
        "payee_memory", "tag", "item", "subtask", "project", "routine", "routine_step",
        "routine_log", "external_event", "focus_session", "focus_segment_log",
        "ladder", "exercise", "ladder_state", "workout_template", "template_slot",
        "program", "program_day", "workout_session", "session_exercise", "set_log",
        "program_day_log", "setting", "measurement",
    ]

    // MARK: export

    static func exportJSON(db: TandemDatabase) throws -> Data {
        var cols: [String: [String]] = [:]
        var out: [String: [[String: Any]]] = [:]
        try db.read { d in
            for t in tables {
                cols[t] = try String.fetchAll(d, sql: "SELECT name FROM pragma_table_info(?)", arguments: [t])
                out[t] = try Row.fetchAll(d, sql: "SELECT * FROM \(t)").map { r in
                    var row: [String: Any] = [:]
                    for c in cols[t] ?? [] { row[c] = jsonValue(r[c]) }
                    return row
                }
            }
        }
        let doc: [String: Any] = [
            "version": version,
            "exported_at": Int64(Date().timeIntervalSince1970 * 1000),
            "tables": out,
        ]
        return try JSONSerialization.data(withJSONObject: doc, options: [.prettyPrinted, .sortedKeys])
    }

    /// Writes the pack to a temp file for sharing (AirDrop / Files / mail).
    static func writeExportFile(db: TandemDatabase) throws -> URL {
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmm"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("tandem-pack-\(df.string(from: Date())).json")
        try exportJSON(db: db).write(to: url, options: .atomic)
        return url
    }

    // MARK: import

    /// Inserts/merges pack rows; returns how many rows were applied.
    /// Every applied row is stamped dirty=1 so it propagates on next sync.
    /// A pack with "replace": true first wipes the synced tables — clean slate
    /// for starter packs (demo rows are removed, not merged).
    @discardableResult
    static func importJSON(db: TandemDatabase, data: Data) throws -> Int {
        guard let doc = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let packTables = doc["tables"] as? [String: [[String: Any]]] else {
            throw NSError(domain: "DataPack", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "not a Tandem pack"])
        }
        var applied = 0
        let now = TandemDatabase.now()
        try db.write { d in
            if (doc["replace"] as? Bool) == true {
                // Tombstone, never hard-delete — the wipe must propagate: every row
                // marked dirty+deleted pushes to the server, so the OTHER device
                // loses its demo rows too instead of keeping them forever.
                for t in tables {
                    try d.execute(sql: "UPDATE \(t) SET deleted_at = ?, updated_at = ?, dirty = 1 WHERE deleted_at IS NULL",
                                  arguments: [now, now])
                }
            }
            for t in tables {
                guard let rows = packTables[t] else { continue }
                let cols = (try? String.fetchAll(d, sql: "SELECT name FROM pragma_table_info(?)", arguments: [t])) ?? []
                for var row in rows {
                    guard row["id"] is String else { continue }
                    row["dirty"] = 1
                    // stamp fresh: imported rows must win LWW over the wipe's
                    // tombstones on other devices, or they'd arrive already dead
                    row["updated_at"] = now
                    row.removeValue(forKey: "deleted_at")
                    let keys = cols.filter { row[$0] != nil }
                    let marks = keys.map { _ in "?" }.joined(separator: ",")
                    let args = StatementArguments(keys.map { dbValue(row[$0]!) })
                    try d.execute(
                        sql: "INSERT OR REPLACE INTO \(t) (\(keys.joined(separator: ","))) VALUES (\(marks))",
                        arguments: args)
                    applied += 1
                }
            }
        }
        return applied
    }

    // MARK: value codecs (same rules as SyncEngine)

    private static func jsonValue(_ v: DatabaseValue) -> Any {
        switch v.storage {
        case .null: return NSNull()
        case .int64(let i): return i
        case .double(let f): return f
        case .string(let s): return s
        case .blob(let b): return b.base64EncodedString()
        }
    }

    private static func dbValue(_ v: Any) -> (any DatabaseValueConvertible)? {
        switch v {
        case is NSNull: return nil
        case let n as NSNumber:
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue ? 1 : 0 }
            if n.doubleValue == n.doubleValue.rounded() { return n.int64Value }
            return n.doubleValue
        case let s as String: return s
        default: return String(describing: v)
        }
    }
}

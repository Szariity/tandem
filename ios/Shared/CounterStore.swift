import Foundation
import GRDB

/// M0 proof: one integer counter persisted in a GRDB database inside the App Group
/// container, read and written by both the app and the widget extension.
struct CounterStore {
    enum StoreError: Error { case noAppGroup }
    private let pool: DatabasePool

    init() throws {
        guard let url = AppGroup.databaseURL else { throw StoreError.noAppGroup }
        pool = try DatabasePool(path: url.path)
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: "kv") { t in
                t.primaryKey("key", .text)
                t.column("value", .integer).notNull()
            }
        }
        try migrator.migrate(pool)
    }

    func value() throws -> Int {
        try pool.read { db in
            try Int.fetchOne(db, sql: "SELECT value FROM kv WHERE key = 'counter'") ?? 0
        }
    }

    @discardableResult
    func increment() throws -> Int {
        try pool.write { db in
            let next = (try Int.fetchOne(db, sql: "SELECT value FROM kv WHERE key = 'counter'") ?? 0) + 1
            try db.execute(sql: """
                INSERT INTO kv (key, value) VALUES ('counter', ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value
                """, arguments: [next])
            return next
        }
    }
}

import Foundation
import GRDB
import TandemCore

/// A bodyweight / tape measurement row (synced — `measurement` table, D31).
struct TDMeasurement: Identifiable, Equatable {
    var id: String
    var kind: String          // weight | waist | chest | hips | arm | thigh | bodyfat
    var value: Double
    var unit: String          // kg | cm | %
    var date: TLocalDate
    var notes: String
}

enum MeasureKind: String, CaseIterable, Identifiable {
    case weight, waist, chest, hips, arm, thigh, bodyfat
    var id: String { rawValue }
    var label: String {
        switch self {
        case .weight: "Weight"; case .waist: "Waist"; case .chest: "Chest"
        case .hips: "Hips"; case .arm: "Arm"; case .thigh: "Thigh"; case .bodyfat: "Body fat"
        }
    }
    var unit: String { self == .bodyfat ? "%" : self == .weight ? "kg" : "cm" }
    var icon: String {
        switch self {
        case .weight: "scalemass.fill"; case .bodyfat: "percent"
        case .waist, .hips: "circle.dashed"; case .chest: "figure.strengthtraining.traditional"
        case .arm: "dumbbell.fill"; case .thigh: "figure.walk"
        }
    }
}

/// GRDB persistence for `measurement`.
final class MeasureRepository {
    let db: TandemDatabase
    init(db: TandemDatabase) { self.db = db }

    static func makeDefault() -> MeasureRepository? {
        guard let db = try? TandemDatabase() else { return nil }
        return MeasureRepository(db: db)
    }

    func load() -> [TDMeasurement] {
        (try? db.read { d in
            try Row.fetchAll(d, sql: """
                SELECT id, kind, value, unit, date, notes FROM measurement
                WHERE deleted_at IS NULL ORDER BY date DESC, created_at DESC
                """).compactMap { r -> TDMeasurement? in
                guard let date = (r["date"] as String?).flatMap(TLocalDate.init(iso:)) else { return nil }
                return TDMeasurement(id: r["id"], kind: r["kind"], value: r["value"],
                                     unit: r["unit"], date: date, notes: r["notes"])
            }
        }) ?? []
    }

    func save(_ m: TDMeasurement) {
        let now = TandemDatabase.now()
        try? db.write { d in
            try d.execute(sql: """
                INSERT INTO measurement (id, created_at, updated_at, deleted_at, rev, dirty,
                                         kind, value, unit, date, notes)
                VALUES (?, ?, ?, NULL, 0, 1, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET updated_at = excluded.updated_at, dirty = 1,
                    kind = excluded.kind, value = excluded.value, unit = excluded.unit,
                    date = excluded.date, notes = excluded.notes
                """, arguments: [m.id, now, now, m.kind, m.value, m.unit,
                                 m.date.iso, m.notes])
        }
    }

    func delete(_ id: String) {
        let now = TandemDatabase.now()
        try? db.write { d in
            try d.execute(sql: "UPDATE measurement SET deleted_at = ?, updated_at = ?, dirty = 1 WHERE id = ?",
                          arguments: [now, now, id])
        }
    }
}

/// Observable body-measurement state — same write-through pattern as the other stores.
@Observable final class MeasureStore {
    var rows: [TDMeasurement] = []
    private(set) var repo: MeasureRepository?

    init(repo: MeasureRepository? = MeasureRepository.makeDefault()) {
        self.repo = repo
        reload()
    }

    func reload() { rows = repo?.load() ?? [] }

    func log(kind: MeasureKind, value: Double, date: TLocalDate, notes: String = "") {
        let m = TDMeasurement(id: UUID().uuidString, kind: kind.rawValue, value: value,
                              unit: kind.unit, date: date, notes: notes)
        rows.insert(m, at: 0)
        repo?.save(m)
    }

    func delete(_ m: TDMeasurement) {
        rows.removeAll { $0.id == m.id }
        repo?.delete(m.id)
    }

    func series(_ kind: MeasureKind) -> [TDMeasurement] {
        rows.filter { $0.kind == kind.rawValue }.sorted { $0.date < $1.date }
    }

    func latest(_ kind: MeasureKind) -> TDMeasurement? { series(kind).last }

    /// Change vs the reading nearest `days` ago (nil if fewer than 2 points).
    func delta(_ kind: MeasureKind, days: Int = 7) -> Double? {
        let s = series(kind)
        guard s.count >= 2, let last = s.last else { return nil }
        let cutoff = last.date.addDays(-days)
        let baseline = s.last(where: { $0.date <= cutoff }) ?? s.first!
        guard baseline.id != last.id else { return nil }
        return last.value - baseline.value
    }
}

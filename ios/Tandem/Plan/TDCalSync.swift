import Foundation
import EventKit
import CryptoKit
import GRDB
import TandemCore

/// One imported calendar event (external_event row on the read side).
struct TDExtEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Int64      // epoch seconds
    let end: Int64        // epoch seconds
    let allDay: Bool
    let calendarTitle: String

    /// Local calendar date it lands on.
    var date: TLocalDate {
        let c = Calendar.current
        let d = Date(timeIntervalSince1970: TimeInterval(start))
        return TLocalDate(year: c.component(.year, from: d),
                          month: c.component(.month, from: d),
                          day: c.component(.day, from: d))
    }
    var startMinutes: Int {
        let d = Date(timeIntervalSince1970: TimeInterval(start))
        return Calendar.current.component(.hour, from: d) * 60
            + Calendar.current.component(.minute, from: d)
    }
    var endMinutes: Int { startMinutes + max(5, Int(end - start) / 60) }
}

/// One-way calendar pull (04-planner §4.4.3 / D-decisions): EventKit sees every
/// account the phone can see — iCloud, Gmail, Exchange/Teams — with a single
/// permission. Imported rows live in `external_event` and replicate like
/// everything else.
///
/// Dedup guarantee: the row id is a deterministic content hash of
/// (title | start | end | allDay | calendarTitle). Two devices importing the same
/// event produce the SAME id — one synced row, no doubles. Content changes produce
/// a new id while the old row is tombstoned below, so edits update in place.
@Observable final class TDCalSync {
    static let shared = TDCalSync()
    static let didScan = Notification.Name("TDCalSyncDidScan")

    var scanning = false
    var lastScanAt: Date?
    var eventCount = 0
    var lastError: String?

    private let store = EKEventStore()
    private let db: TandemDatabase?
    /// Only tombstone rows this device imported — the other device's imports are its business.
    private var deviceID: String { SyncEngine.shared.deviceID }

    private init() {
        db = try? TandemDatabase()
        // rescan when iOS tells us the calendar db changed (event added in Calendar.app etc)
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.scan()
        }
    }

    var authorized: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    /// Launch + foreground hook — never prompts, only scans if already granted.
    func scanIfAuthorized() {
        guard authorized else { return }
        scan()
    }

    /// Settings button — asks permission, then scans.
    func requestAccessAndScan() {
        let status = EKEventStore.authorizationStatus(for: .event)
        if status == .fullAccess { scan(); return }
        if status == .denied || status == .restricted {
            lastError = "Calendar access is off — enable Tandem in Settings → Privacy & Security → Calendars"
            return
        }
        Task { @MainActor in
            do {
                let ok = try await store.requestFullAccessToEvents()
                if ok { self.scan() } else { self.lastError = "Calendar access declined" }
            } catch {
                self.lastError = error.localizedDescription
            }
        }
    }

    func scan() {
        guard !scanning, let db else { return }
        scanning = true
        lastError = nil
        let cal = Calendar.current
        let from = cal.date(byAdding: .day, value: -7, to: Date())!
        let to = cal.date(byAdding: .day, value: 90, to: Date())!
        let pred = store.predicateForEvents(withStart: from, end: to, calendars: nil)
        let events = store.events(matching: pred)
        struct Hit {
            let id, title, calTitle: String
            let start, end: Int64
            let allDay: Bool
        }
        var hits: [Hit] = []
        var seen = Set<String>()
        for e in events {
            let calTitle = e.calendar?.title ?? "Calendar"
            let key = "\(e.title ?? "")|\(Int(e.startDate.timeIntervalSince1970))|\(Int(e.endDate.timeIntervalSince1970))|\(e.isAllDay ? 1 : 0)|\(calTitle)"
            let digest = SHA256.hash(data: Data(key.utf8))
            let id = "cal-" + digest.prefix(12).map { String(format: "%02x", $0) }.joined()
            guard seen.insert(id).inserted else { continue } // EventKit can double-report multi-day events
            hits.append(Hit(id: id, title: e.title ?? "(no title)", calTitle: calTitle,
                            start: Int64(e.startDate.timeIntervalSince1970),
                            end: Int64(e.endDate.timeIntervalSince1970),
                            allDay: e.isAllDay))
        }
        let now = TandemDatabase.now()
        let me = deviceID
        do {
            try db.write { d in
                // upsert — same content hash lands on the same row on every device
                for h in hits {
                    try d.execute(sql: """
                        INSERT INTO external_event
                            (id, created_at, updated_at, deleted_at, rev, dirty,
                             title, start, end, all_day, calendar_title, color, source_device_id)
                        VALUES (?, ?, ?, NULL, 0, 1, ?, ?, ?, ?, ?, NULL, ?)
                        ON CONFLICT(id) DO UPDATE SET
                            updated_at = excluded.updated_at,
                            deleted_at = NULL, dirty = 1,
                            title = excluded.title, start = excluded.start,
                            end = excluded.end, all_day = excluded.all_day,
                            calendar_title = excluded.calendar_title,
                            source_device_id = excluded.source_device_id
                        """, arguments: [h.id, now, now, h.title, h.start, h.end,
                                         h.allDay ? 1 : 0, h.calTitle, me])
                }
                // tombstone MY previously-imported rows that vanished from the scan —
                // but never rows the OTHER device imported (it owns those)
                let ids = hits.map(\.id)
                let placeholders = ids.isEmpty ? "''" : ids.map { _ in "?" }.joined(separator: ",")
                var args: [Any] = [now, now, me]
                args.append(contentsOf: ids)
                try d.execute(sql: """
                    UPDATE external_event SET deleted_at = ?, updated_at = ?, dirty = 1
                    WHERE deleted_at IS NULL AND source_device_id = ? AND id NOT IN (\(placeholders))
                    """, arguments: StatementArguments(args))
            }
            eventCount = hits.count
            lastScanAt = Date()
            NotificationCenter.default.post(name: Self.didScan, object: nil)
        } catch {
            lastError = "Import failed: \(error.localizedDescription)"
        }
        scanning = false
    }
}

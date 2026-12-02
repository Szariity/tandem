import Foundation
import GRDB
import SwiftUI
import UIKit

/// Device-to-device sync over the VM mutation log (server/sync_server.py).
/// The server is opaque: payloads are full-row JSON snapshots, merge rule is
/// per-record last-write-wins on the row's own updated_at. Local writes never
/// wait on the network — they set dirty=1 and the engine drains them.
@Observable
final class SyncEngine {
    static let shared = SyncEngine()

    /// Baked-in endpoint. The URL is not a secret — it's just a DNS name.
    /// The secret (sync key) is delivered per-device via pairing and lives in Keychain.
    static let defaultServerURL = "https://tandem-sync.southafricanorth.cloudapp.azure.com"

    // MARK: config + status (what Settings shows)

    var serverURL = "" { didSet { kvSet("sync.url", serverURL) } }
    var apiKey = "" { didSet { Keychain.set(apiKey) } }
    var deviceID = ""
    var lastSeq: Int64 = 0
    var lastSyncAt: Date? = nil
    var lastError: String? = nil
    var pending = 0
    var syncing = false
    var linking = false
    var enabled: Bool { !serverURL.isEmpty && !apiKey.isEmpty }

    private let db: TandemDatabase?
    private var timer: Timer? = nil
    private var cols: [String: [String]] = [:]   // table -> column names (PRAGMA cache)

    /// Tables that replicate (everything with syncCols — kv stays local-only).
    private let tables = [
        "account", "category", "txn", "budget", "recurring_rule", "scheduled_txn",
        "payee_memory", "tag", "item", "subtask", "project", "routine", "routine_step",
        "routine_log", "external_event", "focus_session", "focus_segment_log",
        "ladder", "exercise", "ladder_state", "workout_template", "template_slot",
        "program", "program_day", "workout_session", "session_exercise", "set_log",
        "program_day_log", "setting", "measurement",
    ]

    private init() {
        db = try? TandemDatabase()
        guard let db else { return }
        serverURL = kvGet("sync.url") ?? ""
        if serverURL.isEmpty { serverURL = SyncEngine.defaultServerURL }
        apiKey = Keychain.get() ?? ""
        if apiKey.isEmpty, let legacy = kvGet("sync.key"), !legacy.isEmpty {
            apiKey = legacy                 // migrate legacy kv-stored key once
            Keychain.set(legacy)
            kvSet("sync.key", "")
        }
        lastSeq = Int64(kvGet("sync.last_seq") ?? "0") ?? 0
        deviceID = kvGet("sync.device_id") ?? ""
        if deviceID.isEmpty {
            deviceID = UUID().uuidString
            kvSet("sync.device_id", deviceID)
        }
        // column whitelist per table — payloads are filtered to real columns
        try? db.read { d in
            for t in tables {
                cols[t] = try String.fetchAll(d, sql: "SELECT name FROM pragma_table_info(?)", arguments: [t])
            }
        }
    }

    // MARK: lifecycle

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.cycle()
        }
        NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil, queue: .main) { [weak self] _ in self?.cycle() }
        cycle()
    }

    /// One push+pull pass. Safe to call any time; self-throttles while running.
    func cycle() {
        guard enabled, !syncing else { refreshPending(); return }
        syncing = true
        Task { [weak self] in
            guard let self else { return }
            defer { Task { @MainActor in self.syncing = false } }
            await self.pushDirty()
            await self.pullRemote()
            await MainActor.run { self.refreshPending() }
        }
    }

    /// Awaitable variant for pull-to-refresh — the spinner stays until rows land.
    /// Returns false when the cycle failed (callers surface a toast).
    @MainActor
    func cycleAndWait() async -> Bool {
        guard enabled, !syncing else { refreshPending(); return enabled }
        syncing = true
        defer { syncing = false }
        await pushDirty()
        await pullRemote()
        refreshPending()
        return lastError == nil
    }

    // MARK: pairing — "Link this device" flow (key delivered over TLS, stored in Keychain)

    /// Registers a claim on the server, then polls until an admin approves it.
    /// Nothing secret ships in the binary — the key arrives after approval.
    func linkDevice() {
        guard !linking, !serverURL.isEmpty else { return }
        linking = true
        lastError = nil
        let nonce = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        Task { [weak self] in
            guard let self else { return }
            let body = try? JSONSerialization.data(withJSONObject: [
                "device_id": self.deviceID, "nonce": nonce])
            guard let body,
                  await self.request(path: "/sync/claim", method: "POST", body: body) != nil else {
                await MainActor.run { self.linking = false }
                return
            }
            let deadline = Date().addingTimeInterval(300)
            while Date() < deadline {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                let still = await MainActor.run { self.linking }
                guard still else { return }
                let poll = "/sync/claim?device_id=\(self.deviceID)&nonce=\(nonce)"
                guard let data = await self.request(path: poll, method: "GET", quiet: true),
                      let doc = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                else { continue }
                if let key = doc["key"] as? String, !key.isEmpty {
                    await MainActor.run {
                        self.apiKey = key
                        self.linking = false
                        self.lastError = nil
                        self.cycle()
                    }
                    return
                }
            }
            await MainActor.run {
                self.linking = false
                if self.apiKey.isEmpty { self.lastError = "link timed out — not approved" }
            }
        }
    }

    func cancelLink() { linking = false }

    func unlink() { apiKey = "" }   // didSet deletes the Keychain item

    // MARK: kv

    private func kvGet(_ k: String) -> String? {
        (try? db?.read { try String.fetchOne($0, sql: "SELECT value FROM kv WHERE key = ?", arguments: [k]) }) ?? nil
    }
    private func kvSet(_ k: String, _ v: String) {
        try? db?.write { d in
            try d.execute(sql: "INSERT INTO kv (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                          arguments: [k, v])
        }
    }

    private func refreshPending() {
        guard let db else { return }
        pending = (try? db.read { d in
            var n = 0
            for t in tables {
                n += (try Int.fetchOne(d, sql: "SELECT COUNT(*) FROM \(t) WHERE dirty = 1") ?? 0)
            }
            return n
        }) ?? 0
    }

    // MARK: push — dirty rows become mutations

    private struct OutMut {
        let table: String, id: String, op: String, payload: [String: Any], ts: Int64
    }

    private func dirtyBatch() -> [OutMut] {
        guard let db else { return [] }
        var out: [OutMut] = []
        try? db.read { d in
            for t in tables {
                guard out.count < 500 else { return }
                let rows = try Row.fetchAll(d, sql: "SELECT * FROM \(t) WHERE dirty = 1 LIMIT 200")
                for r in rows {
                    var p: [String: Any] = [:]
                    for c in (cols[t] ?? []) {
                        p[c] = jsonValue(r[c])
                    }
                    guard let id = p["id"] as? String else { continue }
                    let del = (p["deleted_at"] as? Int64) != nil
                    out.append(OutMut(table: t, id: id, op: del ? "delete" : "upsert",
                                      payload: p, ts: (p["updated_at"] as? Int64) ?? 0))
                }
            }
        }
        return out
    }

    /// GRDB DatabaseValue -> JSON-safe value. Blobs become base64 strings.
    private func jsonValue(_ v: DatabaseValue) -> Any {
        switch v.storage {
        case .null: return NSNull()
        case .int64(let i): return i
        case .double(let f): return f
        case .string(let s): return s
        case .blob(let b): return b.base64EncodedString()
        }
    }

    private func pushDirty() async {
        let batch = dirtyBatch()
        guard !batch.isEmpty else { return }
        let body: [String: Any] = [
            "device_id": deviceID,
            "mutations": batch.map {
                ["table": $0.table, "id": $0.id, "op": $0.op, "client_ts": $0.ts, "payload": $0.payload]
            },
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body),
              await request(path: "/sync/push", method: "POST", body: data) != nil else { return }
        // clear dirty only on rows that didn't move during the flight
        try? db?.write { d in
            for m in batch {
                try d.execute(sql: "UPDATE \(m.table) SET dirty = 0 WHERE id = ? AND updated_at = ?",
                              arguments: [m.id, m.ts])
            }
        }
        await MainActor.run { self.lastSyncAt = Date(); self.lastError = nil }
    }

    // MARK: pull — apply remote mutations with LWW

    private func pullRemote() async {
        // first attach: cursor 0 + nothing dirty locally -> hydrate from snapshot
        let isFirst = lastSeq == 0
        let path = isFirst && pendingRows() == 0
            ? "/sync/snapshot?device_id=\(deviceID)"
            : "/sync/pull?since=\(lastSeq)&device_id=\(deviceID)"
        guard let data = await request(path: path, method: "GET") else { return }
        guard let doc = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let muts = doc["mutations"] as? [[String: Any]],
              let maxSeq = (doc["max_seq"] as? NSNumber)?.int64Value else { return }

        var applied = 0
        try? db?.write { d in
            for m in muts {
                guard let t = m["table"] as? String, let id = m["id"] as? String,
                      let payload = m["payload"] as? [String: Any],
                      tables.contains(t) else { continue }
                let remoteTS = (payload["updated_at"] as? NSNumber)?.int64Value ?? 0
                let localTS = (try? Int64.fetchOne(d, sql: "SELECT updated_at FROM \(t) WHERE id = ?",
                                                   arguments: [id])) ?? nil
                if let localTS, localTS > remoteTS { continue }   // local newer — we win, our push will overwrite later
                var row = payload
                row["dirty"] = 0                                  // applied remotely -> not ours to push
                let keys = (cols[t] ?? []).filter { row[$0] != nil }
                let marks = keys.map { _ in "?" }.joined(separator: ",")
                let args = StatementArguments(keys.map { dbValue(row[$0]!) })
                try d.execute(sql: "INSERT OR REPLACE INTO \(t) (\(keys.joined(separator: ","))) VALUES (\(marks))",
                              arguments: args)
                applied += 1
            }
        }
        if maxSeq > lastSeq {
            lastSeq = maxSeq
            kvSet("sync.last_seq", String(maxSeq))
        }
        // a parsed response IS a successful sync — update even when 0 rows moved,
        // otherwise "Synced at" freezes whenever nothing changed
        await MainActor.run { self.lastSyncAt = Date(); self.lastError = nil }
    }

    private func pendingRows() -> Int {
        (try? db?.read { d in
            var n = 0
            for t in tables where n == 0 {
                n += (try Int.fetchOne(d, sql: "SELECT 1 FROM \(t) WHERE dirty = 1 LIMIT 1") != nil ? 1 : 0)
            }
            return n
        }) ?? 0
    }

    /// JSON value -> GRDB statement argument.
    private func dbValue(_ v: Any) -> (any DatabaseValueConvertible)? {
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

    // MARK: http

    private func request(path: String, method: String, body: Data? = nil, quiet: Bool = false) async -> Data? {
        guard let base = URL(string: serverURL.trimmingCharacters(in: .whitespaces)),
              let url = URL(string: path, relativeTo: base) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 12
        if !apiKey.isEmpty { req.setValue(apiKey, forHTTPHeaderField: "X-Sync-Key") }
        if let body { req.setValue("application/json", forHTTPHeaderField: "Content-Type"); req.httpBody = body }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                if !quiet { await MainActor.run { self.lastError = "HTTP \(code)" } }
                return nil
            }
            return data
        } catch {
            if !quiet { await MainActor.run { self.lastError = error.localizedDescription } }
            return nil
        }
    }
}

/// Single-item Keychain wrapper for the sync key — the OS vault, not a plist.
private enum Keychain {
    private static let q: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.tandem.sync",
        kSecAttrAccount as String: "key",
    ]

    static func get() -> String? {
        var item: CFTypeRef?
        var query = q
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ value: String) {
        SecItemDelete(q as CFDictionary)
        guard !value.isEmpty else { return }
        var item = q
        item[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(item as CFDictionary, nil)
    }
}

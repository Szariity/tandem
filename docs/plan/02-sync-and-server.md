# 02 — Sync and Server

## 1. Goals

1) SYN-1 Data is identical across iPhone, iPad and (later) Windows.
2) SYN-2 Every device works fully offline; changes queue locally and upload when online.
3) SYN-3 No silent data loss. Money records are never silently overwritten.
4) SYN-4 A fresh install (or a reinstall after the 7-day sideload expiry) restores everything by pairing and pulling.
5) SYN-5 The server is simple enough to run unattended on one small Azure VM.

## 2. Design summary

1) **Model**: record-level sync with a single server-assigned, strictly increasing **revision counter** (`rev`). Each device remembers the highest `rev` it has pulled (`cursor`).
2) **The server is schema-agnostic**: it stores every row as `(table, id, rev, updated_at, deleted, data JSON)`. It does not know the meaning of the fields. New client tables or columns need no server change. The only table-specific server knowledge is the list of **conservative tables** (§5).
3) **Transport**: HTTPS JSON. Two endpoints do the work: `push` and `pull`. A WebSocket only says "something changed, pull now".
4) No push notifications exist (free provisioning), so background freshness relies on `BGAppRefreshTask` and on pull-at-foreground.

## 3. Server

### 3.1 Stack and hosting

1) Node.js 22 LTS, TypeScript (strict), Fastify, `better-sqlite3` (WAL mode), `ws` via `@fastify/websocket`. Tests with the built-in Node test runner.
2) Runs as a system service on the Azure VM (systemd unit `tandem-server` on Linux; if the VM is Windows, run under NSSM or as a scheduled task at boot — **OPEN Q3**: VM operating system).
3) **Caddy** in front as reverse proxy with automatic Let's Encrypt TLS. Hostname: the VM's Azure DNS label (`<label>.<region>.cloudapp.azure.com`) or a custom domain (**OPEN Q4**). Azure NSG must allow inbound 80 and 443 only; the Node process listens on `127.0.0.1:8787`.
4) Data directory `/var/lib/tandem/` (or `C:\tandem-data\`): `tandem.db`, `blobs/`, `backups/`.
5) Config via environment: `TANDEM_DATA_DIR`, `TANDEM_PORT`, `TANDEM_BACKUP_SAS_URL` (optional).

### 3.2 Server database

```sql
CREATE TABLE record (
  tbl        TEXT NOT NULL,
  id         TEXT NOT NULL,
  rev        INTEGER NOT NULL,          -- global revision at last change
  updated_at INTEGER NOT NULL,          -- client timestamp (ms) of the winning write
  deleted    INTEGER NOT NULL DEFAULT 0,
  data       TEXT NOT NULL,             -- JSON object of the row (empty object when deleted)
  device_id  TEXT NOT NULL,             -- device that made the winning write
  PRIMARY KEY (tbl, id)
);
CREATE INDEX record_rev ON record(rev);
CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);      -- 'rev' counter, schema version
CREATE TABLE device (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, platform TEXT NOT NULL,   -- ios | ipados | windows
  token_hash TEXT NOT NULL, created_at INTEGER NOT NULL, last_seen_at INTEGER, revoked INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE pairing_code (code_hash TEXT PRIMARY KEY, expires_at INTEGER NOT NULL);
CREATE TABLE history (                                               -- every overwritten or rejected version
  tbl TEXT NOT NULL, id TEXT NOT NULL, rev INTEGER NOT NULL, data TEXT NOT NULL,
  device_id TEXT NOT NULL, reason TEXT NOT NULL, at INTEGER NOT NULL  -- reason: overwritten | conflict_rejected | deleted
);
```

`history` is the safety net for SYN-3: nothing a device ever sent is discarded for 180 days.

### 3.3 Auth (single owner, per-device tokens)

1) There are no user accounts. Trust is established by **pairing**.
2) On the VM: `tandem-server pair` prints an 8-character code (A–Z, 2–9, no ambiguous characters), valid 10 minutes, single use.
3) Device: Settings → Sync → enter server URL + code → `POST /v1/pair`. Server returns a `device_id` and a random 32-byte token (base64url). Server stores only `sha256(token)`.
4) Every other request sends `Authorization: Bearer <token>`. Revoked or unknown token → `401`; the client shows "This device is no longer paired".
5) `tandem-server devices` lists devices; `tandem-server revoke <device_id>` revokes. Settings → Sync → Devices shows the same list via the API.
6) Rate limit `/v1/pair` to 5 attempts per minute per IP.

### 3.4 API (all JSON, prefix `/v1`)

1) `POST /pair` — body `{ code, name, platform }` → `{ device_id, token, server_time }`.
2) `GET /status` — → `{ server_time, rev, device: { id, name } }`. Used for the connection test and clock-skew check.
3) `POST /sync/push` — body:
   ```json
   { "changes": [ { "tbl": "txn", "id": "…", "base_rev": 41, "updated_at": 1790000000000, "deleted": false, "data": { } } ] }
   ```
   Max 500 changes per request. Response:
   ```json
   { "results": [ { "tbl": "txn", "id": "…", "status": "applied", "rev": 57 },
                  { "tbl": "txn", "id": "…", "status": "conflict", "server": { "rev": 55, "updated_at": 0, "deleted": false, "data": { } } } ],
     "rev": 57 }
   ```
   The whole push is one SQLite transaction; each change is evaluated independently by the rules in §5.
4) `GET /sync/pull?since=<rev>&limit=500` — → `{ "changes": [ { tbl, id, rev, updated_at, deleted, data } ], "next": <rev>, "more": true|false }`, ordered by `rev` ascending. Includes changes made by the calling device (the client ignores rows whose `rev` it already has).
5) `GET /sync/live` — WebSocket. Server sends `{ "rev": n }` whenever the counter advances. Client sends nothing except pings. Token passed as `?token=` query (WebSocket cannot set headers on all platforms).
6) `GET /devices`, `DELETE /devices/:id` — device management.
7) `GET /export` — full dump `{ rev, records: [...] }` for backup/debug.
8) `GET /widget/snapshot` — only if the widget fallback is activated (see `08-widgets-notifications.md` §6).
9) Errors: `{ "error": { "code": "string", "message": "string" } }` with proper HTTP status. Codes: `unauthorized`, `bad_request`, `too_large`, `rate_limited`, `server_error`.

### 3.5 Backup

1) Nightly at 02:00 server time: `VACUUM INTO backups/tandem-YYYYMMDD.db`; keep 30 daily files.
2) If `TANDEM_BACKUP_SAS_URL` is set, upload the file to Azure Blob Storage.
3) `tandem-server restore <file>` replaces the database (server must be stopped). After a restore the server writes a new `meta.epoch` UUID; clients that see a changed epoch in `/status` perform a **full resync** (§4.5).

## 4. Client sync engine (iOS `TandemData/Sync`, Windows later)

### 4.1 Local bookkeeping

1) Every synced row has `rev` and `dirty` (see `01-architecture.md` §6.9). Any repository write sets `updated_at = now`, `dirty = 1` in the same transaction as the change.
2) Local table `sync_state(key, value)`: `cursor` (last pulled rev), `epoch`, `last_sync_at`, `last_error`.
3) Local table `sync_conflict(id, tbl, record_id, local_data, server_data, server_rev, created_at, resolved_at)` — local only.

### 4.2 Sync cycle (always push, then pull)

1) **Push**: select up to 500 rows with `dirty = 1` across all tables (parents before children is not required — the server does not enforce foreign keys). Send with `base_rev = row.rev`. For each result:
   1) `applied` → set `rev = result.rev`, `dirty = 0` — but only if the row's `updated_at` still equals what was sent (if the user edited it again mid-flight, keep `dirty = 1` and just update `rev`).
   2) `conflict` → apply §5.3.
2) Repeat push until no dirty rows remain.
3) **Pull**: call `pull?since=cursor` repeatedly while `more`. For each change, in one transaction per page:
   1) If the local row is not dirty → overwrite local row with server data (or soft-delete), set `rev`.
   2) If the local row **is dirty** → do not overwrite; leave it for the next push, where the server decides (the push will carry the old `base_rev` and be judged by §5).
   3) Advance `cursor` to `next`.
4) After a pull that changed anything: reload widget timelines (`WidgetCenter.shared.reloadAllTimelines()`), reschedule notifications.

### 4.3 When to sync

1) On app launch and on every return to foreground.
2) 2 seconds after any local write (debounced, coalesced).
3) Immediately when the WebSocket reports a higher `rev` (WebSocket is open only while the app is in the foreground).
4) Every 60 seconds while foregrounded, as a fallback.
5) `BGAppRefreshTask` (`com.tandem.app.refresh`), requested for every 30 minutes; iOS decides the real cadence.
6) Manual "Sync now" in Settings → Sync and pull-to-refresh on Home.

### 4.4 Status and errors (SYN-6)

1) Status dot on Home header: green = synced, grey = offline (changes queued: N), amber = syncing, red = error or unresolved conflicts. Tapping opens Settings → Sync.
2) Settings → Sync shows: server URL, device name, last successful sync time, pending change count, last error text, conflict count, buttons "Sync now", "Full resync", "Unpair".
3) Network failures retry with backoff 2 s, 5 s, 15 s, 60 s, then every 60 s. Never show a blocking alert for sync errors.
4) If `/status` server time differs from device time by more than 5 minutes, show a warning in Settings → Sync (LWW depends on roughly correct clocks).

### 4.5 Full resync

1) Used on first pairing, on epoch change, or manually.
2) First pairing on a device that already has local data (used offline before pairing): push everything (all rows dirty, `base_rev = 0`), then pull from 0.
3) Epoch change: mark all local rows dirty with `base_rev = 0`, set cursor 0, run a cycle. Rules in §5 merge the two sides.

## 5. Conflict rules (server-side, evaluated per change in `push`)

Let `S` = current server record (may not exist), `C` = incoming change.

### 5.1 Fast paths

1) `S` does not exist → apply.
2) `C.base_rev == S.rev` → apply (the device had the latest version).
3) `C.data` deep-equals `S.data` and `C.deleted == S.deleted` → `applied` with the existing rev (idempotent retry).

### 5.2 True conflict (`C.base_rev < S.rev` and content differs)

1) **Standard tables** (everything not listed in item 2): **last write wins by `updated_at`**. If `C.updated_at > S.updated_at` → apply, and copy `S` into `history` with reason `overwritten`. Otherwise reject as `conflict` (the client then accepts the server version silently) and copy `C` into `history` with reason `conflict_rejected`. Ties are broken by `device_id` string order.
2) **Conservative tables** — `txn`, `account`, `budget`, `scheduled_txn`, `recurring_rule`: never auto-pick a winner when both sides changed content. Reject with `conflict`, copy `C` into `history`. Exception: **edit beats delete** — if exactly one side is a deletion and the other an edit, the edit wins automatically (a deleted money record reappears rather than an edit vanishing).

### 5.3 Client handling of a `conflict` result

1) Standard tables: overwrite the local row with `server.data`, set `rev`, clear `dirty`. No UI.
2) Conservative tables: insert a `sync_conflict` row holding both versions; set the local row to the **server** version (so totals match other devices) and clear `dirty`. Surface in Home → Needs attention and Settings → Sync → Conflicts. The review screen shows both versions side by side with differing fields highlighted and buttons "Keep this device's version" (re-writes the local version as a new edit, which then pushes with the fresh `base_rev`) and "Keep other version" (just marks resolved).

### 5.4 Referential safety on the client

1) A pulled row may reference a parent that is deleted or not yet present. Repositories must tolerate missing parents: show "Uncategorised" for a missing category, "Unknown account" for a missing account, no project for a missing project. Never crash, never drop the child.
2) Deleting a parent on the client: categories and accounts with transactions cannot be hard-deleted — they are **archived** (`archived = 1`). Projects: tasks move to no project. See module docs.

## 6. Tables that sync

All tables defined in `03-finance.md` §9, `04-planner.md` §9, `05-focus-pomodoro.md` §7, `06-gym.md` §9, plus `setting` and `tag`. Not synced: `sync_state`, `sync_conflict`, mirrored EventKit events (each device reads its own calendars; Windows gets them through the synced `external_event` snapshot table described in `04-planner.md` §6).

## 7. Tests required (SYN-T)

1) Two simulated devices editing different rows offline → both converge.
2) Same standard-table row edited on both → later `updated_at` wins on both; loser present in `history`.
3) Same `txn` edited on both → conflict surfaced on the second pusher; after "Keep this device's version" both converge to it.
4) `txn` deleted on A, edited on B → edit survives on both.
5) Push interrupted after server commit but before client receives the response → retry is idempotent (rule 5.1.3).
6) Fresh device pairing pulls 20 000 records in pages without duplicates.
7) Epoch change triggers full resync and converges.
8) Row edited locally while its push is in flight stays dirty and syncs on the next cycle.

#!/usr/bin/env python3
"""Tandem sync server — single-user append-only mutation log.

The server is deliberately opaque: it never parses entity payloads. Clients
send full-row JSON snapshots; the log stores them verbatim and hands them back
on pull. Conflict resolution (LWW on the row's own updated_at) lives entirely
client-side — keeping this service ~30 lines of real logic and tiny on RAM.

Endpoints (all require X-Sync-Key unless NO_AUTH for local probes):
  GET  /sync/health                      -> {ok, max_seq}
  POST /sync/push                        -> {device_id, mutations:[{table,id,op,payload}]} -> {ok, max_seq, accepted}
  GET  /sync/pull?since=N&device=D       -> {mutations:[{seq,device_id,table,id,op,payload}], max_seq}
  GET  /sync/snapshot?device=D           -> latest payload per (table,id) + max_seq
"""

import json
import os
import sqlite3
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

DB_PATH = os.environ.get("SYNC_DB", "/opt/tandem-sync/sync.db")
API_KEY = os.environ.get("SYNC_KEY", "")
HOST = os.environ.get("SYNC_HOST", "127.0.0.1")  # TLS terminates at Caddy; never expose raw
PORT = int(os.environ.get("SYNC_PORT", "8420"))
MAX_BATCH = 2000
MAX_BODY = 8 * 1024 * 1024  # 8MB — single-user payloads are KBs, this is a ceiling not a target

SCHEMA = """
CREATE TABLE IF NOT EXISTS mutations (
    seq        INTEGER PRIMARY KEY AUTOINCREMENT,
    device_id  TEXT NOT NULL,
    tbl        TEXT NOT NULL,
    rid        TEXT NOT NULL,
    op         TEXT NOT NULL,
    payload    TEXT NOT NULL,
    client_ts  INTEGER NOT NULL DEFAULT 0,
    server_ts  INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_mut_tbl_rid ON mutations(tbl, rid, seq);
"""


def db():
    con = sqlite3.connect(DB_PATH, timeout=15)
    con.execute("PRAGMA journal_mode=WAL")
    con.execute("PRAGMA synchronous=NORMAL")
    return con


def init_db():
    os.makedirs(os.path.dirname(DB_PATH), exist_ok=True)
    with db() as con:
        con.executescript(SCHEMA)


def row_to_mut(r):
    return {
        "seq": r[0], "device_id": r[1], "table": r[2], "id": r[3],
        "op": r[4], "payload": json.loads(r[5]), "client_ts": r[6],
    }


class Handler(BaseHTTPRequestHandler):
    server_version = "TandemSync/1.0"
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass  # journald stays clean; errors surface in responses

    # ---- helpers ----

    def _auth(self) -> bool:
        if not API_KEY:
            return True
        import hmac
        return hmac.compare_digest(self.headers.get("X-Sync-Key", ""), API_KEY)

    def _json(self, code: int, obj):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _deny(self):
        if not self._auth():
            ip = self.headers.get("X-Forwarded-For", self.client_address[0]).split(",")[0].strip()
            print(f"auth fail from {ip} on {self.path}", flush=True)
            self._json(401, {"error": "unauthorized"})
            return True
        return False

    # ---- GET ----

    def do_GET(self):
        u = urlparse(self.path)
        if u.path == "/sync/health":
            if self._deny():
                return
            with db() as con:
                mx = con.execute("SELECT COALESCE(MAX(seq),0) FROM mutations").fetchone()[0]
            return self._json(200, {"ok": True, "max_seq": mx})

        if u.path == "/sync/pull":
            if self._deny():
                return
            q = parse_qs(u.query)
            try:
                since = int(q.get("since", ["0"])[0])
            except ValueError:
                return self._json(400, {"error": "bad since"})
            device = q.get("device_id", [""])[0]
            with db() as con:
                rows = con.execute(
                    "SELECT seq,device_id,tbl,rid,op,payload,client_ts FROM mutations"
                    " WHERE seq > ? AND device_id != ? ORDER BY seq LIMIT ?",
                    (since, device, MAX_BATCH)).fetchall()
                mx = con.execute("SELECT COALESCE(MAX(seq),0) FROM mutations").fetchone()[0]
            return self._json(200, {"mutations": [row_to_mut(r) for r in rows], "max_seq": mx})

        if u.path == "/sync/snapshot":
            if self._deny():
                return
            q = parse_qs(u.query)
            device = q.get("device_id", [""])[0]
            with db() as con:
                # latest mutation per (tbl, rid)
                rows = con.execute("""
                    SELECT m.seq, m.device_id, m.tbl, m.rid, m.op, m.payload, m.client_ts
                    FROM mutations m
                    JOIN (SELECT tbl, rid, MAX(seq) s FROM mutations GROUP BY tbl, rid) l
                      ON l.tbl = m.tbl AND l.rid = m.rid AND l.s = m.seq
                    WHERE m.device_id != ?
                    """, (device,)).fetchall()
                mx = con.execute("SELECT COALESCE(MAX(seq),0) FROM mutations").fetchone()[0]
            return self._json(200, {"mutations": [row_to_mut(r) for r in rows], "max_seq": mx})

        return self._json(404, {"error": "not found"})

    # ---- POST ----

    def do_POST(self):
        u = urlparse(self.path)
        if u.path != "/sync/push":
            return self._json(404, {"error": "not found"})
        if self._deny():
            return
        try:
            n = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            n = 0
        if n <= 0 or n > MAX_BODY:
            return self._json(400, {"error": "bad body"})
        try:
            doc = json.loads(self.rfile.read(n))
        except (ValueError, UnicodeDecodeError):
            return self._json(400, {"error": "bad json"})

        device = str(doc.get("device_id", ""))[:64]
        muts = doc.get("mutations")
        if not device or not isinstance(muts, list):
            return self._json(400, {"error": "device_id + mutations required"})
        if len(muts) > MAX_BATCH:
            return self._json(400, {"error": "batch too large"})

        now = int(time.time() * 1000)
        accepted = 0
        try:
            with db() as con:
                for m in muts:
                    tbl = str(m.get("table", ""))[:64]
                    rid = str(m.get("id", ""))[:128]
                    op = str(m.get("op", "upsert"))[:8]
                    payload = m.get("payload")
                    if not tbl or not rid or payload is None:
                        continue
                    con.execute(
                        "INSERT INTO mutations(device_id,tbl,rid,op,payload,client_ts,server_ts)"
                        " VALUES (?,?,?,?,?,?,?)",
                        (device, tbl, rid, op, json.dumps(payload, separators=(",", ":")),
                         int(m.get("client_ts", 0) or 0), now))
                    accepted += 1
                mx = con.execute("SELECT COALESCE(MAX(seq),0) FROM mutations").fetchone()[0]
        except sqlite3.Error:
            return self._json(500, {"error": "store"})

        return self._json(200, {"ok": True, "accepted": accepted, "max_seq": mx})


if __name__ == "__main__":
    init_db()
    srv = ThreadingHTTPServer((HOST, PORT), Handler)
    print(f"tandem-sync listening on {HOST}:{PORT}", flush=True)
    srv.serve_forever()

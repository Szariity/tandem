# Tandem sync server

Single-user append-only mutation log. The server is opaque — it stores full-row
JSON snapshots and hands them back; all merge logic (per-record LWW on the
row's `updated_at`) lives in the app's `SyncEngine`.

Runs on the devisin Azure VM: `tandem-sync.service`, dir `/opt/tandem-sync`,
bound to `127.0.0.1:8420` (localhost only — never expose raw). TLS terminates
at **Caddy** (`/etc/caddy/Caddyfile`), which reverse-proxies
`https://tandem-sync.southafricanorth.cloudapp.azure.com` → `127.0.0.1:8420`
with an auto-renewed Let's Encrypt cert. SQLite at `/opt/tandem-sync/sync.db`.

## Endpoints

All requests need `X-Sync-Key` (in `/opt/tandem-sync/.env`) EXCEPT the claim
pair — pairing IS the bootstrap; the device nonce is the proof.

1) `GET /sync/health` → `{ok, max_seq}`
2) `POST /sync/push` body `{device_id, mutations:[{table,id,op,client_ts,payload}]}` → `{ok, accepted, max_seq}`
3) `GET /sync/pull?since=N&device_id=D` → mutations with `seq > N` from *other* devices + `max_seq`
4) `GET /sync/snapshot?device_id=D` → latest payload per (table,id) — first-attach hydration
5) `POST /sync/claim` `{device_id, nonce}` — unauthed, registers a pending pair request (10-min expiry)
6) `GET /sync/claim?device_id=D&nonce=N` — unauthed, `{status: pending}` or `{status: approved, key}` — the key is released ONLY to a claim matching the exact nonce
7) `POST /sync/approve` `{device_id}` — authed; approves a pending claim (admin action)

## Pairing a device (the only way the key reaches the app)

The app ships with the URL pre-filled (it's just a DNS name, not a secret).
There is no key in the binary or in git.

1) On the device: Settings → Sync → **Link this device** → it polls "waiting for approval".
2) On the VM (or from anywhere with the key): approve the claim —
   `sudo journalctl -u tandem-sync -f` shows `sync claim pending: device <id>`, then:
   `curl -X POST http://127.0.0.1:8420/sync/approve -H "X-Sync-Key: $(sudo grep -oP 'SYNC_KEY=\K.*' /opt/tandem-sync/.env)" -d '{"device_id":"<full id>"}'`
3) The app picks up the key on its next poll and stores it in the iOS Keychain.
   From then on it pushes/pulls on its own.

## Connectivity — HTTPS via Caddy (REQUIRED: iOS ATS blocks plain HTTP)

Two Azure-portal steps (need Bjorn's login), then everything is automatic:

1) Public IP resource → **Configuration → DNS name label** → set `tandem-sync`
   → FQDN becomes `tandem-sync.southafricanorth.cloudapp.azure.com`
2) `vm-devisinNSG` → **inbound rule**: TCP `443`, source `Any` (phone syncs from
   cellular — its IP is unpredictable; open 443 is normal HTTPS posture).
   Do NOT open 8420 — it stays localhost-only.

Caddy retries cert issuance until DNS + 443 are live — no restart needed.
App setting: `https://tandem-sync.southafricanorth.cloudapp.azure.com` + key.

Security notes: the key (256-bit, constant-time compare) and all data travel
inside TLS only; bad-key attempts are logged to journald with source IP
(`journalctl -u tandem-sync | grep "auth fail"`). If the IPA or key leaks:
generate a new key into `.env`, `systemctl restart tandem-sync`, update the
app setting — no other changes needed.

## Ops

1) Logs: `sudo journalctl -u tandem-sync -f`
2) DB: `/opt/tandem-sync/sync.db` (back up by copying the file)
3) Key: `/opt/tandem-sync/.env` (`SYNC_KEY=...`, root 600)
4) Redeploy: `scp server/sync_server.py ... /tmp/` then `sudo cp` into `/opt/tandem-sync/` + `sudo systemctl restart tandem-sync`
5) **Do not touch `/opt/devisin` or restart `devisin.service`** — the Discord bot is live production.

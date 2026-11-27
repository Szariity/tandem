# Tandem sync server

Single-user append-only mutation log. The server is opaque — it stores full-row
JSON snapshots and hands them back; all merge logic (per-record LWW on the
row's `updated_at`) lives in the app's `SyncEngine`.

Runs on the devisin Azure VM: `tandem-sync.service`, dir `/opt/tandem-sync`,
port `8420`, SQLite at `/opt/tandem-sync/sync.db`.

## Endpoints

All requests need `X-Sync-Key` (in `/opt/tandem-sync/.env`).

1) `GET /sync/health` → `{ok, max_seq}`
2) `POST /sync/push` body `{device_id, mutations:[{table,id,op,client_ts,payload}]}` → `{ok, accepted, max_seq}`
3) `GET /sync/pull?since=N&device_id=D` → mutations with `seq > N` from *other* devices + `max_seq`
4) `GET /sync/snapshot?device_id=D` → latest payload per (table,id) — first-attach hydration

## Connectivity (two paths — pick one)

The NSG only allows port 22, so the service is not publicly reachable yet.

1) **Tailscale (recommended, free, private)** — `tailscaled` is installed:
   run `sudo tailscale up` on the VM (one-time auth link), install the
   Tailscale app on iPhone/iPad, then put
   `http://<tailscale-ip>:8420` in the app's Settings → Sync.
   Get the IP with `tailscale ip -4`. No ports opened, no domain, WireGuard-encrypted.
2) **NSG rule** — in the Azure portal, add an inbound rule to `vm-devisinNSG`
   allowing TCP 8420 from your home range (`102.32.0.0/15`), then use
   `http://4.221.170.235:8420`. Publicly exposed on that port — the sync key is
   the only auth, so prefer Tailscale.

## Ops

1) Logs: `sudo journalctl -u tandem-sync -f`
2) DB: `/opt/tandem-sync/sync.db` (back up by copying the file)
3) Key: `/opt/tandem-sync/.env` (`SYNC_KEY=...`, root 600)
4) Redeploy: `scp server/sync_server.py ... /tmp/` then `sudo cp` into `/opt/tandem-sync/` + `sudo systemctl restart tandem-sync`
5) **Do not touch `/opt/devisin` or restart `devisin.service`** — the Discord bot is live production.

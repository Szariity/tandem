#!/usr/bin/env bash
# Deploy tandem-sync to the devisin VM. Run from repo root:
#   scp server/sync_server.py server/tandem-sync.service server/deploy.sh \
#       azureuser@4.221.170.235:/tmp/
#   ssh -i ~/.ssh/devisin_azure azureuser@4.221.170.235 'bash /tmp/deploy.sh'
set -euo pipefail

# service user (same pattern as 'devisin')
id -u tandemsync >/dev/null 2>&1 || sudo useradd -r -s /usr/sbin/nologin tandemsync

sudo mkdir -p /opt/tandem-sync
sudo cp /tmp/sync_server.py /opt/tandem-sync/sync_server.py
sudo cp /tmp/tandem-sync.service /etc/systemd/system/tandem-sync.service

# one shared API key for this single-user service — generated once, kept in .env
if [ ! -f /opt/tandem-sync/.env ]; then
  KEY=$(python3 -c "import secrets;print(secrets.token_urlsafe(24))")
  echo "SYNC_KEY=$KEY" | sudo tee /opt/tandem-sync/.env >/dev/null
  sudo chmod 600 /opt/tandem-sync/.env
  echo "=== NEW SYNC KEY (put this in the app's Settings → Sync) ==="
  sudo cat /opt/tandem-sync/.env
  echo "==========================================================="
fi

sudo chown -R tandemsync:tandemsync /opt/tandem-sync
sudo systemctl daemon-reload
sudo systemctl enable --now tandem-sync
sleep 1
systemctl status tandem-sync --no-pager | head -8

# local smoke test (no auth on health if SYNC_KEY unset; else use the key)
KEY=$(sudo grep -oP 'SYNC_KEY=\K.*' /opt/tandem-sync/.env || true)
curl -s -H "X-Sync-Key: $KEY" http://127.0.0.1:8420/sync/health && echo

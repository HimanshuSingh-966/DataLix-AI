#!/usr/bin/env bash
# One-time per-project setup. Run with sudo.
#
# Usage:
#   sudo ./setup.sh --project datalix --port 8001 --domain datalix.duckdns.org \
#        [--source-dir /opt/datalix/python_backend] \
#        [--export-dir datalix_exports] \
#        [--service-user www-data]
#
# Idempotent: safe to re-run. Never overwrites an existing .env.

set -euo pipefail

PROJECT="" PORT="" DOMAIN="" SOURCE_DIR="" EXPORT_DIR="app_exports"
SERVICE_USER="www-data"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project)      PROJECT="$2"; shift 2 ;;
    --port)         PORT="$2"; shift 2 ;;
    --domain)       DOMAIN="$2"; shift 2 ;;
    --source-dir)   SOURCE_DIR="$2"; shift 2 ;;
    --export-dir)   EXPORT_DIR="$2"; shift 2 ;;
    --service-user) SERVICE_USER="$2"; shift 2 ;;
    *) echo "unknown arg: $1" >&2; exit 1 ;;
  esac
done

[[ -n "$PROJECT" && -n "$PORT" && -n "$DOMAIN" ]] || {
  echo "usage: setup.sh --project X --port N --domain D [--source-dir S] [--export-dir E] [--service-user U]" >&2
  exit 1
}
[[ $EUID -eq 0 ]] || { echo "run with sudo" >&2; exit 1; }

SERVICE="$PROJECT-api"
APP_DIR="/opt/$PROJECT/backend"
LOG_DIR="/opt/$PROJECT/logs"
EXPORT_PATH="/tmp/$EXPORT_DIR"
HERE="$(cd "$(dirname "$0")" && pwd)"

# Directories
mkdir -p "$APP_DIR" "$LOG_DIR" "$EXPORT_PATH"

# Service user (idempotent)
id -u "$SERVICE_USER" >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin "$SERVICE_USER"
chown "$SERVICE_USER":"$SERVICE_USER" "$EXPORT_PATH" "$LOG_DIR"

# Copy source (never .env, venv, caches)
if [[ -n "$SOURCE_DIR" ]]; then
  rsync -a --delete \
    --exclude .env --exclude venv --exclude __pycache__ --exclude '.git' \
    "$SOURCE_DIR"/ "$APP_DIR"/
fi

# Secrets must already exist, created by hand
[[ -f "$APP_DIR/.env" ]] || { echo "missing $APP_DIR/.env: create it from .env.example first" >&2; exit 1; }
chmod 600 "$APP_DIR/.env"
chown -R "$SERVICE_USER":"$SERVICE_USER" "$APP_DIR"

# Python venv
[[ -d "$APP_DIR/venv" ]] || python3 -m venv "$APP_DIR/venv"
"$APP_DIR/venv/bin/pip" install -q --upgrade pip
"$APP_DIR/venv/bin/pip" install -q -r "$APP_DIR/requirements.txt"

# systemd unit
export PROJECT PORT DOMAIN APP_DIR SERVICE_USER
envsubst '${PROJECT} ${PORT} ${DOMAIN} ${APP_DIR} ${SERVICE_USER}' \
  < "$HERE/api.service.tpl" > "/etc/systemd/system/$SERVICE.service"
systemctl daemon-reload
systemctl enable --now "$SERVICE"

# nginx site
envsubst '${PROJECT} ${PORT} ${DOMAIN}' \
  < "$HERE/nginx-site.tpl" > "/etc/nginx/sites-available/$SERVICE"
ln -sfn "/etc/nginx/sites-available/$SERVICE" "/etc/nginx/sites-enabled/$SERVICE"
nginx -t && systemctl reload nginx

# TLS (skip if cert already exists: avoids Let's Encrypt rate limits)
if ! certbot certificates 2>/dev/null | grep -q "Domain: $DOMAIN"; then
  certbot --nginx -d "$DOMAIN" --non-interactive --agree-tos \
    --redirect -m "admin@$DOMAIN"
fi

# Health check
for i in {1..15}; do
  curl -sf "http://127.0.0.1:$PORT/health" && exit 0
  sleep 1
done
echo "health check failed" >&2
journalctl -u "$SERVICE" -n 50 --no-pager >&2
exit 1

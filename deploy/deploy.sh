#!/usr/bin/env bash
# Update an already-provisioned project. Run after setup.sh.
#
# Usage:
#   ./deploy.sh --project datalix --source-dir /opt/datalix/python_backend [--git]
#
# --git pulls the source repo first (fast-forward only).

set -euo pipefail

PROJECT="" SOURCE_DIR="" GIT=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project)    PROJECT="$2"; shift 2 ;;
    --source-dir) SOURCE_DIR="$2"; shift 2 ;;
    --git)        GIT=1; shift ;;
    *) echo "unknown arg: $1" >&2; exit 1 ;;
  esac
done

[[ -n "$PROJECT" && -n "$SOURCE_DIR" ]] || {
  echo "usage: deploy.sh --project X --source-dir S [--git]" >&2; exit 1; }

SERVICE="$PROJECT-api"
APP_DIR="/opt/$PROJECT/backend"
PORT="$(grep -oP '^PORT=\K[0-9]+' "$APP_DIR/.env")"

if [[ $GIT -eq 1 ]]; then
  git -C "$SOURCE_DIR" pull --ff-only
fi

# Sync code, keep secrets and venv
rsync -a --delete \
  --exclude .env --exclude venv --exclude __pycache__ --exclude '.git' \
  "$SOURCE_DIR"/ "$APP_DIR"/

# Pick up new dependencies
"$APP_DIR/venv/bin/pip" install -q -r "$APP_DIR/requirements.txt"

# Restart service
systemctl restart "$SERVICE"

# Health check
for i in {1..15}; do
  curl -sf "http://127.0.0.1:$PORT/health" && exit 0
  sleep 1
done
echo "health check failed, last logs:" >&2
journalctl -u "$SERVICE" -n 50 --no-pager >&2
exit 1

# deploy

Generic systemd + nginx deployment scripts. One set, reused for every project on the VM.
Project-specific values come from arguments, never from hardcoded names.

## Prerequisites

- Ubuntu/Debian VM with: `python3`, `python3-venv`, `nginx`, `certbot` (with `python3-certbot-nginx`), `rsync`, `git`, `envsubst` (package `gettext-base`)
- DNS subdomain (e.g. DuckDNS) pointed at the VM public IP
- Oracle Cloud Security List: ingress TCP 80 and 443 from `0.0.0.0/0`

## Layout on the server

```
/opt/<project>/
  backend/
    .env            # secrets, created by hand, never in git
    venv/
    main.py
    requirements.txt
  logs/
```

## One-time setup

```bash
sudo ./setup.sh --project datalix --port 8001 --domain datalix.duckdns.org \
  --source-dir /opt/datalix/python_backend \
  --export-dir datalix_exports
```

Before running, create the `.env` by hand:

```bash
sudo mkdir -p /opt/datalix/backend
sudo cp .env.example /opt/datalix/backend/.env
sudo nano /opt/datalix/backend/.env   # fill real values
sudo chmod 600 /opt/datalix/backend/.env
```

## Updates

```bash
./deploy.sh --project datalix --source-dir /opt/datalix/python_backend --git
```

## Next project on same VM

Same scripts, new values. Pick an unused port and a new subdomain:

```bash
sudo ./setup.sh --project other --port 8002 --domain other.duckdns.org --source-dir /opt/other/backend
```

Each project gets its own systemd unit (`<project>-api.service`), nginx site, port, and export dir.
Scripts never touch another project's service or site.

## Security

- These scripts run as root. Review before running. Never `curl | bash`.
- `.env` stays on the server only, mode 600. It is excluded from every rsync.
- Backend binds `127.0.0.1` only; nginx is the sole public entry point.

## Troubleshooting

```bash
systemctl status <project>-api
journalctl -u <project>-api -n 100 --no-pager
nginx -t
```

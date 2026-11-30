# Proxmox deployment guide

No live server or tunnel has been changed. These are operator steps for a separately approved deployment.

Use a Linux VM or an LXC configured to support Docker's required nesting/cgroups. Keep the host updated and allocate enough RAM/disk for the Swift compiler, PostgreSQL and image builds. Follow your Proxmox security policy for container privileges; a VM avoids many nested-container restrictions.

1. Install Docker Engine and Compose using Docker's instructions for your Linux distribution.
2. Clone the repository and check out the reviewed commit.
3. Copy Deploy/.env.example to Deploy/.env. Set a random hexadecimal POSTGRES_PASSWORD and `PUBLIC_ORIGIN=https://your-game-domain.example` (no trailing slash). To also allow a LAN address, list both separated by a comma, e.g. `PUBLIC_ORIGIN=https://hex.example.com,http://10.0.0.39:8088`, and set ALLOW_INSECURE_LAN=true for the plain-http entry. Phones need the HTTPS address to install the PWA. Keep WEB_BIND=127.0.0.1 for a local reverse proxy. If the tunnel or reverse proxy runs on another host, set TRUSTED_PROXY to its IP so each player gets their own rate limit. Do not expose the database.
4. Run `docker compose --project-directory Deploy config --quiet` and `docker compose --project-directory Deploy up -d --build --wait`.
5. Check `docker compose --project-directory Deploy ps`, `curl -f http://localhost:8088/api/health`, and the container logs. A successful health response is not full gameplay validation.
6. Route your approved HTTPS hostname to the web service. Forward both `/api/` and `/ws`; nginx already handles WebSocket upgrades. Keep the browser and API on the same origin.
7. If explicitly choosing the optional tunnel container, set TUNNEL_TOKEN privately, configure its hostname service as `http://web:80`, then run `docker compose --project-directory Deploy --profile tunnel up -d`. Do not replace an existing tunnel without reviewing its current routes.
8. Test two independent devices, a complete match, reconnect, pending decisions and process restart before sharing the link widely.

## Backup and restore

Keep the named database volume. `docker compose down` preserves it; `down -v` deletes it. Before updates, take a PostgreSQL backup on the Linux host:

```sh
umask 077
docker compose --project-directory Deploy exec -T db pg_dump -U hexfrontier -d hexfrontier -Fc > hexfrontier.dump
```

For a restore, stop server/web to prevent writes, start the database, and restore a reviewed backup:

```sh
docker compose --project-directory Deploy stop server web
docker compose --project-directory Deploy exec -T db pg_restore -U hexfrontier -d hexfrontier --clean --if-exists < hexfrontier.dump
docker compose --project-directory Deploy up -d --wait
```

Restore replaces the current database contents; do this only on the intended instance. Test restoration in a separate environment first. Existing browser seat cookies work only when their corresponding persisted credentials remain in the restored database.

Deploy/update.sh builds and starts the reviewed checkout without deleting volumes. Inspect migration changes before updating. Rollback may require the matching database backup when storage schemas change. Keep one authoritative server replica. Local container builds and integration checks passed; validate the actual deployment host and devices before release. See TESTING.md for the exact coverage and remaining checks.

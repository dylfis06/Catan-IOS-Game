# Hexfrontier web client

The browser client uses React, TypeScript and PixiJS. Its authoritative rules and AI run in the existing Swift engine through the Vapor server. The native SwiftUI/SpriteKit application remains a separate supported client. Browser solo games require the server; cached PWA assets do not provide offline gameplay.

## Windows development

Install Node.js 22, Docker Desktop with Linux containers, and the Swift toolchain described in the root README. Complete any Windows restart requested by WSL before using Docker. From PowerShell in the repository:

```powershell
if (!(Test-Path Deploy/.env)) { Copy-Item Deploy/.env.example Deploy/.env }
# Edit Deploy/.env: choose a random hexadecimal POSTGRES_PASSWORD.
# For the complete container stack set PUBLIC_ORIGIN=http://localhost:8088
docker compose --project-directory Deploy up -d --build --wait
Start-Process http://localhost:8088
```

For frontend hot reload, set `PUBLIC_ORIGIN=http://localhost:5173` in Deploy/.env, recreate the server, and run:

```powershell
docker compose --project-directory Deploy up -d --build db server
Set-Location Web
npm.cmd ci
npm.cmd run dev
```

Open http://localhost:5173. Vite proxies `/api/` and `/ws` to port 8080. The configured origin must exactly match the browser address. For multiple human players, use separate browser profiles or private windows: tabs in one profile share the same seat cookie. Share the lobby code or invite URL. The host fills unused seats with bots, all humans mark Ready, and the host starts the game.

```powershell
# From the repository root
. ./Scripts/Enter-SwiftEnvironment.ps1
swift test
Set-Location Web
npm.cmd run build
npm.cmd test
npx.cmd playwright install chromium
npm.cmd run test:e2e
```

For real backend browser tests, run the complete container stack with origin 8088, then set `$env:BASE_URL='http://localhost:8088'` and `$env:INTEGRATION='1'` before `npm.cmd run test:e2e`. See TESTING.md for coverage and verification limits.

Run the Linux Swift/server tests against PostgreSQL with `docker compose --project-directory Deploy --profile test run --build --rm tests`. The test profile reuses the server build image; it does not publish additional ports. Use a disposable local database for automated tests. Set `$env:FULL_MATCH='1'` to include the longer real-network match through victory; run browser integration tests with `npm.cmd run test:e2e -- --workers=2`.

The first Linux build can take several minutes. Subsequent test runs can omit `--build`; the test profile mounts current source read-only and retains separate Linux compiler-cache volumes. On constrained Windows hosts, use `--workers=1` for browser integration tests. After creating the local `hexfrontier-tests` image, `docker compose --project-directory Deploy build --build-arg BUILD_IMAGE=hexfrontier-tests server` can reuse its compiler outputs. Only use a trusted local builder image; CI and normal builds default to the official Swift image.

## Installation and data

Serve through HTTPS for phone access and PWA installation. On iPhone use Safari's Share → Add to Home Screen. Android supports installation through its browser menu. Localhost on a phone refers to the phone, not your PC. Phone installation and real Safari/Android testing remain required release checks.

The room code is an invitation, not an authentication secret. A private HttpOnly cookie restores your seat. Clearing browser data loses that credential; there is no account recovery. The host can explicitly replace a disconnected human with a bot, permanently revoking the old seat. Games and receipts persist in PostgreSQL. Never run `docker compose down -v` against a database you want to keep.

Deployment, protocol, and security details are in PROXMOX_DEPLOYMENT.md, NETWORK_PROTOCOL.md, SECURITY.md, and MULTIPLAYER_ARCHITECTURE.md.

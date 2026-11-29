# Web and multiplayer validation

## Observed results

The saved Windows Swift test run passed 69 core tests and 7 multiplayer actor tests (76 total). Actor coverage includes complete matches with mixed player counts, private snapshots, duplicate delivery, stale/conflicting commands, persistence failure, pending trade recovery, and discard/robber recovery. These are engine/session tests, not network tests.

The production frontend build and all 3 Vitest tests passed again on 2026-11-28. The build retains a nonfatal main-chunk size warning. Chromium desktop and phone-viewport menu checks passed (2 tests). All 8 real-server multiplayer scenarios passed across the desktop run on November 24 and phone run on November 28: 2 humans/1 bot, 3 humans, 4 humans, and 1 human/3 bots on each viewport. Each uses independent authenticated clients, actual PostgreSQL persistence, a placement through the visible UI, synchronized state, duplicate/stale command rejection, reload/rejoin, and private-view checks.

A complete real-network match passed on November 24: one browser-controlled human seat and three server bots played from setup to an engine-declared 10-point victory. The test took 3.9 minutes and captured the actual victory dialog. An active-game process-restart test passed on November 28: the saved settlement, full private game view, room sequence, and idempotency receipt survived a real server restart; replaying the command did not duplicate the placement. These results were obtained against the local Docker stack, not mock responses.

Desktop and portrait board screenshots were inspected. Phone viewport emulation is not a real iPhone or Safari test. Compose configuration validation and JavaScript syntax checks for the service worker and restart script passed.

The Linux release server compiled successfully using Swift 6.4.2 in Docker. On 2026-11-28, all 78 Linux XCTest tests passed: 69 core, 7 multiplayer-session, and 2 live HTTP/PostgreSQL tests. The latter open real loopback HTTP connections and verify authentication, origin rejection, private snapshots, persisted pending trades/discards, and duplicate-command handling. PostgreSQL, the server, and nginx passed their health checks. Direct Windows Vapor compilation remains unsupported by its native dependencies; the independent game package still supports Windows. No new GitHub Actions or Xcode build result is claimed.

The first real browser run found a WebSocketKit event-loop precondition crash. Callback registration now executes on the socket event loop; real snapshots, UI commands, presence, and complete gameplay subsequently worked. The bot scheduler also retains wake-ups arriving while its previous loop exits. Pixi uses its CSP-compatible non-eval fallback. Test harness fixes preserve independent cookie stores, account for the randomized starting player, and avoid unnecessary browser contexts for API-only checks. Traces retain actions, DOM snapshots and network data without continuously capturing animated canvases; explicit board/winner screenshots remain available.

## Reproducible checks

```powershell
. ./Scripts/Enter-SwiftEnvironment.ps1
swift test
Set-Location Web
npm.cmd ci
npm.cmd run build
npm.cmd test
npx.cmd playwright install chromium
npm.cmd run test:e2e
```

With the complete Docker stack serving localhost:8088:

```powershell
$env:BASE_URL='http://localhost:8088'
$env:INTEGRATION='1'
$env:FULL_MATCH='1'
npm.cmd run test:e2e -- --workers=1
Set-Location ..
node Web/scripts/restart-test.mjs
docker compose --project-directory Deploy --profile test run --build --rm tests
```

The restart test deliberately restarts the local server. Run it against a disposable test stack, never during a real match. CI uses an isolated database and removes that database afterward.

`.github/workflows/web-multiplayer.yml` builds the client, runs root Swift tests and server database tests on Linux, builds Compose, and runs independent browser sessions plus restart checks. Existing iOS workflows are unchanged. Failed browser runs upload Playwright traces and screenshots; integration failures print container logs. Inspect all job results before release.

## Outstanding acceptance checks

Test Safari/iPhone Home Screen, Android, touch gestures, accessibility, and slow/offline recovery on real devices. Perform a manual browser review of trading and development-card flows; automated coverage does not exercise every visual state on every device. Verify the new multiplayer workflow and existing native iOS jobs on GitHub Actions. No live Proxmox deployment or Cloudflare tunnel change has been performed.

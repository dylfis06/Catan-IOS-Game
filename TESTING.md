# Web and multiplayer validation

## Observed results

The saved Windows Swift test run passed 69 core tests and 7 multiplayer actor tests (76 total). Actor coverage includes complete matches with mixed player counts, private snapshots, duplicate delivery, stale/conflicting commands, persistence failure, pending trade recovery, and discard/robber recovery. These are engine/session tests, not network tests.

On 2026-11-24 the production frontend build and all 3 Vitest tests passed again. The build reports a 572 kB main JavaScript chunk warning. Chromium desktop and phone-viewport menu checks also passed again (2 tests); 8 real-server browser checks were skipped without INTEGRATION=1. Phone viewport emulation is not a real iPhone or Safari test. Compose configuration validation and JavaScript syntax checks for the service worker and restart script passed.

The Vapor dependency graph resolves on Windows, but compilation fails in upstream native dependencies (Unix headers and BoringSSL). The production server targets Linux. Docker Desktop and WSL were installed on 2026-11-24. Virtual Machine Platform was enabled with exit code 3010 (restart required); Windows must restart before Docker's Linux engine can run. Successful Linux server compilation, PostgreSQL integration, and real multiplayer browser tests must be recorded after the runtime starts. Do not treat the workflows' existence as a passing CI run.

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
npm.cmd run test:e2e
Set-Location ..
node Web/scripts/restart-test.mjs
```

The restart test deliberately restarts the local server. Run it against a disposable test stack, never during a real match. CI uses an isolated database and removes that database afterward.

`.github/workflows/web-multiplayer.yml` builds the client, runs root Swift tests and server database tests on Linux, builds Compose, and runs independent browser sessions plus restart checks. Existing iOS workflows are unchanged. Failed browser runs upload Playwright traces and screenshots; integration failures print container logs. Inspect all job results before release.

## Outstanding acceptance checks

Run the Linux server and database tests, all real-server browser scenarios, a complete network match through victory, network trade/discard reconnect scenarios, and active-game server restart recovery. Inspect the actual board in portrait and landscape. Test Safari/iPhone Home Screen, Android, touch gestures, accessibility, and slow/offline recovery on real devices. Verify both existing native iOS jobs on GitHub Actions. No live Proxmox deployment or Cloudflare tunnel change has been performed.

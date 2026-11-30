> *Catan is a trademark of Catan GmbH. This is an unofficial fan project and isn't affiliated with or endorsed by them.*

# 🏝️ CATAN PWA

This is my take on the classic board game **Catan**, built to play right on your iPhone or iPad.

Gather resources, build roads and settlements, trade with friends, and race to 10 victory points. No app store needed, since it runs in your browser and can be added to your home screen like a regular app.

## 🙌 About
This is a personal project I made for fun and to learn. Feedback and ideas are always welcome, so feel free to open an issue!

---


## 🎮 How to Play

### 1. Open the game
Go to **[https://hex.dillypuu.com](https://hex.dillypuu.com)** in any web browser. That's it, there's nothing to download!

### 2. Learn the rules
New to Catan, or need a refresher? Tap the **[Rules / How to Play]** button on the main menu for a step-by-step guide to playing.

### 3. Add it to your device (optional)
You can install the game so it opens like a regular app, without the browser bars.

**On iPhone / iPad (Safari):**
1. Open the game in **Safari**.
2. Tap the **Share** button (the square with an arrow pointing up).
   - On newer versions of iOS, you may need to tap the **⋯** button first, then **Share**.
3. Scroll down and tap **Add to Home Screen**.
4. If you see an **Open as Web App** switch, make sure it's turned on.
5. Tap **Add** in the top-right corner.
6. The game icon will now be on your home screen. Tap it to play!

**On Windows (Chrome or Edge):**
1. Open the game in **Google Chrome** or **Microsoft Edge**.
2. Look for the **install icon** (a little computer with a down arrow) on the right side of the address bar and click it.
   - Don't see it? In **Chrome**, click the **⋮** menu → **Cast, save, and share** → **Install page as app**.
   - In **Edge**, click the **⋯** menu → **Apps** → **Install this site as an app**.
3. Click **Install**.
4. The game will now show up in your **Start menu**. You can also right-click it there to **pin it to your taskbar** or desktop.

# Hexfrontier

Hexfrontier is the name of the game in the code. One repository holds two ways to play it:

- **The web game (PWA).** This is the main version, and it's live at **https://hex.dillypuu.com**. It runs in any modern browser, can be installed to a home screen, and supports solo games against bots and private multiplayer tables. It needs a connection to the server, including for solo games.
- **The native iOS/iPadOS app.** A SwiftUI and SpriteKit app that plays offline against bots with no server or account. It's built from the same Swift rules engine and AI as the web game.

## Current status (November 30, 2026)

- **Live.** The web game is hosted on a Proxmox LXC container (CT 110) and published through a Cloudflare Tunnel at https://hex.dillypuu.com. It's also reachable on the home network at http://10.0.0.39:8088.
- **Recent changes, all merged and deployed:**
  - [#1](https://github.com/whotookdielon/Catan-IOS-Game/pull/1) fixed the "Origin is not allowed" error on the public address and labels bot difficulty as Easy, Medium and Hard.
  - [#3](https://github.com/whotookdielon/Catan-IOS-Game/pull/3) gives bots real names, keeps Confirm reachable when Legal locations is open, and rate-limits each player separately behind the tunnel.
  - [#4](https://github.com/whotookdielon/Catan-IOS-Game/pull/4) reworked the in-game screen: the board fills the screen with player cards and a menu floating over it, actions sit in a bottom bar, and playback speed now really paces bot moves.
  - [#5](https://github.com/whotookdielon/Catan-IOS-Game/pull/5) centers the island on screen and makes the +1 / −1 resource flashes show on PC too.
- **Testing is local.** All GitHub Actions workflows are turned off, so nothing runs automatically on a push or pull request. Changes are tested on a development machine before they're merged (see [Running it locally](#running-it-locally)).
- **The native iOS app is behind.** It was last installed and checked on a real iPhone before the gameplay overhaul. Its newer changes haven't been through a fresh device check, and the workflow that builds the unsigned IPA is turned off along with the others.

## Playing the web game

From the main menu:

- **Play Solo** starts a 3 or 4 player game against bots. Pick the bot difficulty (Easy, Medium or Hard) and the island (Balanced, or Variable spiral).
- **Multiplayer** creates a private lobby or joins one with its 6-letter room code. The host can share a `/join/CODE` link, fill empty seats with bots, and start once everyone is Ready. Each player picks a piece color.
- **Continue Game** puts you back in your last match on this browser. Your seat is kept in a browser cookie, so clearing site data loses it.
- **How to Play** has a short rules guide, and **Settings** has the playback speed (Slow, Normal, Fast or Instant).

In a game, the board fills the screen. The ☰ menu has Settings, How to Play, the Journal and Exit to main menu. The bottom bar holds Roll Dice, Build, Trade, Cards, Journal and End Turn, with your resources just above it. Trades can go to one opponent or to everyone, and you pick one reply from whoever accepts or counters. Bots are given less common human names, and every bot in a game has its own name. If a human player disconnects, the host can replace them with a bot or abandon the match.

**House rule:** the bank never runs out of resources. Everything else follows the base game. See [RULES.md](RULES.md) for the full rules as implemented.

## How the code fits together

| Location | What it is |
| --- | --- |
| `Sources/HexfrontierCore/` | The rules engine: board generation, legal moves, game state, longest road, scoring, bot AI and save format. Plain Swift with no UI code, so it builds on Windows, Linux and macOS. |
| `Sources/HexfrontierMultiplayer/` | Rooms, seats, lobbies, bot seats and names, and the message protocol shared by the server. |
| `Sources/HexfrontierSimulation/` | `hexfrontier-sim`, which plays thousands of bot-only games to catch stalls, illegal moves and balance problems. |
| `Server/` | The Vapor server. It runs every move through the Swift engine, keeps hidden hands private, stores games in PostgreSQL, and pushes updates to browsers over a WebSocket. |
| `Web/` | The browser client: React, TypeScript and PixiJS, built with Vite. Includes the PWA manifest and a service worker that caches only the app shell. |
| `Hexfrontier/`, `Hexfrontier.xcodeproj` | The native iOS/iPadOS app (SwiftUI and SpriteKit). |
| `Deploy/` | Dockerfiles, `docker-compose.yml`, the nginx config template and `.env.example`. |
| `Tests/`, `Server/Tests/`, `Web/tests/`, `HexfrontierUITests/` | Engine and multiplayer tests, server/database tests, web unit and browser tests, and iOS UI tests. |

## Hosting

The live stack is three Docker containers on CT 110, defined in `Deploy/docker-compose.yml`:

- **web**: nginx serving the built web client on port 8088 and passing `/api/` and `/ws` to the server.
- **server**: the Vapor game server (port 8080, bound to localhost only).
- **db**: PostgreSQL 16, with games kept in a named Docker volume.

Cloudflare Tunnel runs on a separate container on the same network (CT 104, 10.0.0.14) and forwards `hex.dillypuu.com` to `http://10.0.0.39:8088`. The compose file's own optional `tunnel` profile isn't used.

Settings live in `Deploy/.env` (copy it from `Deploy/.env.example`, and never commit it):

- `PUBLIC_ORIGIN` is a comma-separated list of the addresses players use, for example `https://hex.dillypuu.com,http://10.0.0.39:8088`. A browser on any other address gets "Origin is not allowed".
- `ALLOW_INSECURE_LAN=true` is needed while a plain `http://` LAN address is in that list.
- `TRUSTED_PROXY` is the address of the tunnel host (`10.0.0.14`). nginx trusts its `X-Forwarded-For` header, so each player gets their own rate limit instead of everyone sharing the tunnel's.

To update the live game, back up the database first, then rebuild from the deployment checkout on CT 110:

```sh
docker compose --project-directory Deploy exec -T db pg_dump -U hexfrontier -d hexfrontier -Fc > /root/hexfrontier-$(date +%Y%m%d%H%M).dump
git pull
docker compose --project-directory Deploy up -d --build --wait
```

Never run `docker compose down -v` there, because `-v` deletes the database volume. [PROXMOX_DEPLOYMENT.md](PROXMOX_DEPLOYMENT.md) covers restores and the full setup.

## Running it locally

The quickest way to run the whole game is the same Docker stack. With Docker Desktop (Linux containers) running:

```sh
cp Deploy/.env.example Deploy/.env   # then set POSTGRES_PASSWORD and PUBLIC_ORIGIN=http://localhost:8088
docker compose --project-directory Deploy up -d --build --wait
```

Then open http://localhost:8088. The first build takes several minutes.

For live-reloading frontend work, set `PUBLIC_ORIGIN=http://localhost:5173`, start only `db` and `server`, and run the Vite dev server:

```sh
docker compose --project-directory Deploy up -d --build db server
cd Web && npm ci && npm run dev
```

To try multiplayer on one computer, use separate browser profiles or private windows, since tabs in one profile share the same seat.

Tests:

```sh
swift test                                   # rules engine and multiplayer tests
docker compose --project-directory Deploy --profile test run --build --rm tests   # server tests against PostgreSQL
cd Web && npm run build && npm test           # type check, build and web unit tests
INTEGRATION=1 BASE_URL=http://localhost:8088 npm run test:e2e   # real browser tests against the running stack
```

Add `FULL_MATCH=1` to the browser tests to also play a full match to victory. To stress-test the bots:

```sh
swift run -c release hexfrontier-sim --games 1000 --seed 1 --output simulation-results.json
```

The simulator fails if any game stalls or makes an illegal move. [WEB_README.md](WEB_README.md) has Windows-specific steps, and [TESTING.md](TESTING.md) lists what the tests cover.

## The native iOS app

- **On a Mac:** install Xcode 16 or newer, open `Hexfrontier.xcodeproj` (not `Package.swift`), pick the **Hexfrontier** scheme and an iPhone or iPad simulator, and run. It targets iOS/iPadOS 17. For a physical device, choose your team under Signing & Capabilities and keep the bundle identifier `io.github.whotookdielon.hexfrontier`.
- **From Windows:** [WINDOWS_IPHONE_INSTALL.md](WINDOWS_IPHONE_INSTALL.md) explains building an unsigned IPA and sideloading it with Sideloadly and a free Apple Account. That build runs on GitHub Actions, so the **Unsigned iPhone IPA** workflow has to be turned back on first.
- **Rules engine on Windows:** the Swift package builds and tests without Xcode. Install the Swift toolchain and Visual Studio's C++ tools and Windows SDK, then run `. .\Scripts\Enter-SwiftEnvironment.ps1` followed by `swift test`.

`python Scripts/generate_project.py` regenerates the Xcode project after adding source files.

## Known limits

- The web game needs the server. There's no offline play in the browser, even for solo games.
- There are no accounts. Your seat in a game is tied to a browser cookie and can't be recovered if it's cleared.
- Hard bots use heuristic planning, not a fully tuned search. In the last 300-game benchmark, Hard won 190, Medium 102 and Easy 8.
- Artwork is original and procedural, not final illustration. There's no background music or guided tutorial yet.
- The web game hasn't had a formal test pass on real iPhone and Android devices.

## More documentation

| Document | Covers |
| --- | --- |
| [RULES.md](RULES.md) | Game rules as implemented, including the unlimited bank |
| [WEB_README.md](WEB_README.md) | Web client setup on Windows |
| [PROXMOX_DEPLOYMENT.md](PROXMOX_DEPLOYMENT.md) | Hosting, backups and restores |
| [MULTIPLAYER_ARCHITECTURE.md](MULTIPLAYER_ARCHITECTURE.md), [NETWORK_PROTOCOL.md](NETWORK_PROTOCOL.md) | How the server, rooms and messages work |
| [SECURITY.md](SECURITY.md) | Origins, cookies, rate limits and proxy trust |
| [AI_DESIGN.md](AI_DESIGN.md) | How the bots decide what to do |
| [TESTING.md](TESTING.md), [TEST_REPORT.md](TEST_REPORT.md) | Test coverage and recorded results |
| [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md) | Feature checklist for the native app |

Rule references: [official rules](https://www.catan.com/understand-catan/game-rules), [base-game FAQ](https://www.catan.com/faq/basegame). Hexfrontier is an independent implementation and uses no official branding, artwork or rulebook text.

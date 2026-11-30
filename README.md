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

A native, offline iOS/iPadOS settlement strategy game, with a platform-independent Swift rules engine. The native app uses SwiftUI and SpriteKit and requires no server or account.

An additional React/PixiJS browser client and authoritative Swift/Vapor multiplayer server are under development in `Web/` and `Server/`. Browser games require a connection and persist in PostgreSQL. They reuse the native game's Swift rules and AI. See [WEB_README.md](WEB_README.md) for Windows setup, [TESTING.md](TESTING.md) for actual validation and remaining gates, and [PROXMOX_DEPLOYMENT.md](PROXMOX_DEPLOYMENT.md) for deployment instructions. The existing native app and iOS workflows remain intact.

Local Docker validation completed on 2026-11-28: the Linux release server builds, all 78 Swift tests and 3 web unit tests pass, and real browser tests cover eight multiplayer scenarios, a complete match through victory, and active-game restart recovery. Real Safari/Android devices and GitHub Actions still require verification; no live deployment has been performed.

**Development build, not a verified release candidate.** The Windows Swift core has passed 54 XCTest tests and a fresh 1,000-game simulation batch with no stalls or illegal actions. The user reports that GitHub Actions now successfully builds the unsigned simulator app and passes simulator UI tests. The user has since installed the IPA on a physical iPhone and reports all 12 Phase 1 checks passed, including setup, rendering, AI placement, and save/resume. This gameplay/animation overhaul requires a fresh CI build and device review; earlier iPhone results do not validate this revision. See [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md) and [TEST_REPORT.md](TEST_REPORT.md) for validation and remaining work. The checked-in Xcode project opens without reconstruction on a Mac.

## Windows development

The engine, geometry, AI, persistence format, XCTest suite, and simulation executable are one Swift Package. SwiftUI, UIKit, and SpriteKit exist only in `Hexfrontier/`, outside package targets.

1. Enable Windows **Settings → System → Advanced → For developers → Developer Mode** (the location varies by Windows version).
2. Install the Windows SDK and MSVC C++ tooling. Swift's official instructions currently use Visual Studio 2022:

```powershell
winget install --id Microsoft.VisualStudio.2022.Community --exact --force --custom "--add Microsoft.VisualStudio.Component.Windows11SDK.22000 --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64 --add Microsoft.VisualStudio.Component.VC.Tools.ARM64" --source winget
winget install --id Swift.Toolchain -e --source winget
```

If Visual Studio is already installed, use its Installer to add the C++ workload and Windows SDK instead of installing another edition. Follow the [official Swift Windows instructions](https://www.swift.org/install/windows/winget/) for the supported prerequisite versions. Toolchain installers may need elevation. Restart PowerShell after installation so PATH and SDK settings refresh. If SDK discovery fails, use an x64 Native Tools/Developer PowerShell for Visual Studio.

The repository also includes a current-session environment helper:

```powershell
. .\Scripts\Enter-SwiftEnvironment.ps1
swift test
```

It locates Visual Studio via `vswhere`, enters the x64 developer environment, and refreshes Swift's PATH/SDK settings without changing your working directory. If the compiler reports `stdlib.h` missing, install the Windows SDK headers (for example, `winget install --id Microsoft.WindowsSDK.10.0.26100 -e --source winget`) and reopen the shell.

This workspace was tested with Swift 6.4.2, MSVC 14.51, and Windows SDK 10.0.26100. The Swift installer also installed its Python 3.10 prerequisite. A `.build/debug` or `.build/release` symbolic-link warning did not prevent builds/tests here; enabling Windows Developer Mode generally resolves that convenience-link permission issue.

3. In this repository:

```powershell
swift --version
swift test
swift run -c release hexfrontier-sim --games 1000 --seed 1 --output simulation-results.json
swift run -c release hexfrontier-sim --games 300 --seed 10001 --benchmark --output benchmark-results.json
```

`swift test` builds only cross-platform targets. It never attempts to import SpriteKit or compile the iOS application. A modern Swift 6 toolchain is recommended; the package declares Swift tools 5.9 and Swift 5 language compatibility. The same commands work on Linux with a supported Swift toolchain. A clean Docker alternative is `docker run --rm -v "${PWD}:/work" -w /work swift:6.0.3 swift test` with Docker Desktop configured for Linux containers.

The simulator returns a failing process status if any game stalls or attempts an illegal action. Its JSON records every seed, difficulty configuration, winner, true final scores, action count, turn count, time, and failure. Failed games also save `failure-SEED.json`. No draw or action-cap result counts as a win. Use `--max-actions 20000` to set the safety cap.

## macOS CI, without signing

Push this repository to GitHub with Actions enabled. `.github/workflows/ci.yml` runs on every push and pull request and can also be run manually:

- Linux: compile and run core XCTest, 1,000 full games, and a separate mixed-difficulty benchmark.
- macOS 15 ARM64: report the installed Xcode/SDK versions, run core XCTest, build an unsigned simulator app, choose an eligible ARM64 iOS 17+ iPhone destination, and run UI smoke tests.
- Always upload available logs, `.xcresult` bundles, and simulation diagnostics. Xcode failures remain failing workflow steps; log piping uses `pipefail`.

No signing team, certificate, provisioning profile, or Apple account is required for the simulator build. The workflow uses the runner's selected Xcode instead of guessing an installation path. The selector intersects installed, available iPhone devices/runtimes with ARM64 entries from that Xcode's `-showdestinations` output, excluding ineligible destinations. It fails clearly if there is no compatible ARM64 runtime rather than falling back to x86_64. Review [GitHub's runner inventory](https://github.com/actions/runner-images) when changing runner labels.

The generic unsigned build uses `DerivedData/GenericSimulator`. UI tests use `DerivedData/UITests-arm64` and `-destination "platform=iOS Simulator,id=$SIMULATOR_ID,arch=arm64" ARCHS=arm64 ONLY_ACTIVE_ARCH=YES`. These command-line build settings apply to the app, local Swift package dependency, and test target in the same build graph; no project-wide Intel exclusion is imposed on developers. Separate product directories prevent the generic build's cached objects from being reused for the test destination. Destination/runtime inventories, full error logs, and XCTest results are uploaded even on failure.

The user reports a successful simulator UI test rerun after the architecture fix. To run the CI helper regression tests locally: `python -m unittest discover -s Scripts/tests -p 'test_*.py' -v`.

## Install on iPhone from Windows

See [Windows iPhone installation](WINDOWS_IPHONE_INSTALL.md) for the separate **Unsigned iPhone IPA** Actions workflow, artifact download, and Sideloadly installation with a free Apple Account. No Mac or paid membership is needed locally. The app uses the stable identifier `io.github.whotookdielon.hexfrontier`, configured in `Config/AppIdentity.json`. The prior version was installed and Phase 1 tested on iPhone by the user. New changes still require fresh CI/device validation.

## Open, build, and install on a Mac

1. Install Xcode 16 or newer with an iOS simulator runtime; deployment target is iOS/iPadOS 17.
2. Open **Hexfrontier.xcodeproj**, not just `Package.swift`.
3. Select the **Hexfrontier** scheme and an iPhone/iPad simulator, then Run (⌘R).
4. Run UI tests with ⌘U. Run package rules tests with `swift test` in Terminal.
5. For a physical iPhone: retain the configured bundle identifier and select your development team in Signing & Capabilities, enable Developer Mode on the device, connect/pair it with Xcode, select it, and Run. Alternatively, use the Windows installation guide above.

Command-line unsigned build:

```sh
xcodebuild -project Hexfrontier.xcodeproj -scheme Hexfrontier \
  -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

`python Scripts/generate_project.py` deterministically regenerates the project, shared scheme and app icon after adding source files. It is optional for opening the delivered project. No XcodeGen or CocoaPods installation is required.

See [overhaul implementation and acceptance](Docs/OVERHAUL.md) for changed files and remaining device checks.

## Gameplay, playback, and resource overhaul

The resource bank is now explicitly unlimited, an intentional house rule documented in [RULES.md](RULES.md). Building costs and personal ownership checks remain unchanged. Version 1 saves migrate to version 2 without changing the app identity or internal resource cases.

Original simple vector icons show exactly three logs, stacked bricks, a white wool bundle, one golden wheat stalk, and two gray rocks. The hand, trades, costs, cards, ports, resource indicators, and field guide share these assets. Terrain uses six separate cached, hex-clipped illustrations. [Resource preview](Docs/ResourceArtwork.png) shows the actual vectors at 48 and 24 pixels on light and dark backgrounds; [terrain preview](Docs/TerrainArtwork.png) shows the tile artwork. These are asset sheets, not iOS screenshots. See [visual clarity implementation and acceptance checks](Docs/VISUAL_CLARITY.md).

A centralized committed-event queue shows turn/action banners, rolling dice and totals, green number-token pulses (red for a blocked hex), signed hand changes, building/road placement, robber travel, and hidden card backs. Human input and subsequent bot actions wait for the current presentation. **Slow / Normal / Fast / Instant** is a snapping, persisted slider; Fast retains the former 0.45-second Normal action-pause baseline. Instant yields between commands and preserves the journal and required decisions. Strategy and seeded randomness do not depend on playback speed.

Bots now trade to finish specific plans, with value/production/threat checks and remembered-offer cooldowns. All trades show one logical offer with per-rival responses; command/proposal identities and revision checks prevent duplicate or stale execution. Trade quantities show red negatives and green positives from your perspective. End Turn confirms inside the same red **Are you sure?** button, with no system confirmation popup.

Landscape uses a separate narrow control column, leaving the main surface for SpriteKit. Rotation preserves a manually adjusted camera; Reset camera fits the current safe-area viewport. CI retains the unsigned generic build and ARM64 tests and adds a second iPhone display class, with screenshot attachments for both sizes. The unsigned IPA workflow is unchanged.

## Trading and board layout update

The board fills the gameplay surface, with compact player chips above and a hand/action dock below. Landscape places the hand and contextual actions in a side column. Settings, cards, trading, player details, journal, and complex decisions use dismissible sheets; the board keeps its size. Reset camera fits the island between measured overlays. Pan, pinch, tap, and accessible Locations remain available. Player chips scroll horizontally rather than wrapping or compressing names into unreadable text.

Trading defaults to **All**. Every rival responds in seat order, with no resource movement. Review Accepted, Declined, and Countered replies, then choose exactly one trade or close all replies. Final execution revalidates both hands and invalidates all other responses. Individual trades and two-step individual counter-negotiation remain supported. Unaffordable acceptance is grey/disabled and lists missing resources; the engine independently rejects it. Pending proposals and responses survive save/resume, including older saves without a broadcast field.

See [Phase 2 validation](PHASE_2_VALIDATION.md) for device checks and the CI screenshot locations.

## Controls

- Configure three or four players, individual rival difficulties, board mode, and an optional numeric seed.
- Placement highlights every engine-legal location with a gentle pulse; the selected location stays opaque while the others pulse. Tap, then Confirm. Cancel exits the placement tool without spending resources; mandatory setup/free-road decisions offer Choose placement to resume. Locations provides a textual alternative with adjacent terrain descriptions. Reduce Motion keeps highlights steady.
- Roll dice, build, trade, use development cards, and end your turn from the command panel. Unaffordable or unavailable build choices are disabled.
- Pinch to zoom, drag to pan, double-tap or press the target icon to reset the board.
- Required discards, robber victims, development resources, and trade responses appear in the command panel.
- Pause returns to the menu. Every accepted command is validated and atomically saved before it becomes visible. Continue resumes required decisions and bot turns.
- The journal reveals public production and offers, but conceals drawn development cards and stolen resource identity. Opponent hands show counts only.

## Architecture

| Location | Responsibility |
| --- | --- |
| `Sources/HexfrontierCore/Models.swift` | Resources, cards, actions, phases, events, seeded random stream |
| `Board.swift` | Axial hexes, integer corner lattice, adjacency, ports, token generation |
| `GameState.swift` | Queries, legal action enumeration, invariants, scoring |
| `GameEngine.swift` | Transactional command validation, state transitions, public events |
| `LongestRoadCalculator.swift` | Edge-visited longest-trail search |
| `AI.swift` | Redacted observations, difficulty policies, trading and bounded route/economic evaluation |
| `Persistence.swift` | Versioned Codable format and atomic storage |
| `Sources/HexfrontierSimulation` | Headless games and benchmark diagnostics |
| `Hexfrontier/` | Native SwiftUI app, SpriteKit board, app coordinator, preferences/statistics |
| `Tests/`, `HexfrontierUITests/` | Core XCTest and simulator smoke tests |

## Current limits

The app has not yet been accepted as production-ready. Device performance, UI layout, simulator behavior, and exhaustive rules coverage still require validation. Procedural artwork is original but is not final commissioned illustration. Player color selection, synthesized sound cues, and initial event animations are implemented; background music, a guided interactive tutorial, polished resource/card travel animations and exhaustive accessibility/UI coverage remain unfinished. Hard AI is bounded heuristic route/economic planning, not a fully tuned probabilistic opponent-model/Monte Carlo system. The latest 300-game benchmark recorded Hard 190, Medium 102, and Easy 8 wins; these results do not establish optimal play across every setup. See the status document for details.

Rule references: [official rules](https://www.catan.com/understand-catan/game-rules), [base-game FAQ](https://www.catan.com/faq/basegame). Hexfrontier is an independent implementation and uses no official branding, artwork, or copied rulebook prose.

### Menu usability

New expedition's **Done** creates the configured game; the top-left **X** cancels without replacing the save. Invalid numeric seeds disable Done. Existing replacement confirmation remains. Trade quantity controls align at the right edge of every row. Incoming offers open expanded with persistent action buttons; Done dismisses presentation without executing a trade or ending a turn. Pending decisions remain accessible through Review trade and survive save/resume. See [menu behavior and device checks](Docs/MENU_USABILITY.md).

### Counteroffers and card explanations

Trade equivalence compares the exact give/take bundles for both participant identities, including reversed proposer/responder perspectives. Identical counter terms become a normal, validated acceptance; unaffordable originals cannot execute. For All proposals, acceptance records a response and still waits for one selection. Distinct counteroffers remain available, with recent-term memory and the existing negotiation limit preventing repetition. Existing command/revision guards still prevent replayed exchanges.

Every held development card now displays its effect immediately below its title, with wrapping text and the existing Play button. Restricted cards explain whether they were purchased this turn, another card has already been played, or the current phase prevents play. Descriptions do not expose opponents' cards or change timing, effects, or the unlimited bank.

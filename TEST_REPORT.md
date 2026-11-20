# Actual validation report

## November 19, 2026: counteroffer equivalence and development-card descriptions

**Executed on Windows:** 69 Swift XCTest tests passed with zero failures, including seven new counteroffer tests and the existing development-card effect/timing tests. The final run also verifies that all three difficulties accept a favorable original proposal. All 23 Python CI helper tests and structural/Swift grammar validation passed. Grammar parsing is not SwiftUI type checking.

The 1,000-game simulation batch (seeds 1–1000) completed with **zero stalled/failed games and zero illegal actions**, mean 79.034 turns. The 300-game mixed-difficulty benchmark (seeds 10001–10300) also completed with **zero stalls/failures and zero illegal actions**; wins were Easy 11, Medium 101, Hard 188. These results characterize this batch, not optimal-strategy guarantees.

The new tests compare all five quantities and both participant identities in either direction; distinguish changed amounts/types; convert identical counters to normal acceptance; reject unaffordable originals atomically; verify replay protection and normal feedback; preserve deferred All acceptance and single selection; check all difficulties and bounded negotiation; and suppress recently repeated counter terms. Existing card rules remain covered by the unchanged engine tests, including purchase-turn restrictions, hidden victory scoring, robber/Knight, Monopoly, Plenty, and free roads.

Implementation files: `Sources/HexfrontierCore/Models.swift` adds computed trade equivalence and card explanation text (no saved fields); `AI.swift` adds a final counter-response gate using legal acceptance and recent terms; `GameEngine.swift` normalizes identical counters through the existing acceptance transaction and remembers distinct counter terms. `Hexfrontier/Views/GameView.swift` displays wrapping descriptions and restriction reasons under held cards. `GameStore.swift` adds an isolated debug UI fixture. `CounterofferTests.swift` and `HexfrontierUITests.swift` provide regression coverage.

**Pending macOS/iPhone:** Xcode build and simulator execution of the new portrait/landscape descriptions test, including readable wrapping, visible Play controls, and a disabled newly purchased Knight. No iOS compilation or runtime result is claimed. Workflow files, bundle identifier, save schema, artwork, and existing menu behavior are unchanged. Push the commit to run the existing simulator and unsigned IPA workflows.

## November 19, 2026: final menu usability fixes

Executed after the menu changes: **62 Swift XCTest tests passed**, **23 Python CI helper tests passed**, **1,000 simulations and 300 benchmark games completed with zero stalls/failures or illegal actions**. Repository structural validation and Swift grammar parsing passed for 26 files; `git diff --check` passed. These source checks do not type-check SwiftUI.

Targeted simulator coverage was added for aligned 44-point quantity controls in both orientations, incoming Accept/Decline/Counteroffer visibility without scrolling, Done dismissal without accepting or losing a pending offer, pending-offer resume, New Game cancellation preserving the saved hand, Done labeling, and invalid/valid numeric seed handling. Existing simulator tests remain enabled.

**Not executed:** Xcode compilation, simulator tests, runtime alignment/safe-area checks, or physical-device testing of this revision. GitHub Actions cannot validate unpushed local changes; push the commit to trigger the preserved two-size ARM64 UI workflow and unsigned IPA workflow. No local GitHub CLI was available for dispatch. No successful iOS result is claimed.

Presentation changes are confined to `GameView.swift`, `ResourceArtwork.swift`, and `RootView.swift`, plus `HexfrontierUITests.swift`. The rules engine, artwork, AI, save format, bundle ID, and workflow files are unchanged. See `Docs/MENU_USABILITY.md` for behavior and acceptance details.

## November 19, 2026: resource, placement, trading, and terrain clarity

Executed locally on Windows for this revision:

| Check | Actual result |
| --- | --- |
| `swift test`, Swift 6.4.2 | **62 XCTest tests passed, 0 failures** |
| 1,000 simulations, seeds 1–1000 | **1,000 completed; 0 stalled/failed; 0 illegal actions** |
| 300-game benchmark, seeds 10001–10300 | **300 completed; 0 stalled/failed; 0 illegal actions**; Easy 8, Medium 102, Hard 190 wins |
| Python CI helper tests | **23 passed** |
| Swift grammar / repository structural checks | **26 Swift files parsed; passed**; not iOS compiler type checking |
| Original SVG artwork | Generated and rendered; resource sheet inspected at 48px/24px on light/dark backgrounds; all six terrain illustrations inspected with mock number tokens |
| Git whitespace check | Passed |

Eight new core tests cover read-only inventory equations, zero/one/multiple resources, plus/minus bounds, overflow, stale affordability, All/counteroffer perspectives, unchanged saved state, legal placement filtering, selection switching, cancellation, Reduce Motion, and setup/city/free-road previews. Existing rules and regression tests remain intact.

Two new simulator tests exercise bounded trade editing without spending and setup placement selection/cancel/reentry, settlement confirmation, road selection, zoom and rotation, with screenshot attachments. They have **not run here**. Existing simulator tests, ARM64 destinations, Linux simulations, unsigned build and IPA workflows are preserved.

**Pending GitHub Actions/macOS:** Xcode app/type/asset-catalog compilation and execution of the simulator suite on both configured sizes. **Pending physical iPhone:** pulse appearance, touch alignment, clipping, small-screen readability, rendering performance, and updated IPA installation. Windows asset renders and core tests do not establish any of these results. No successful iOS build is claimed for this revision.

See `Docs/VISUAL_CLARITY.md` for changed files, implementation details, and the remaining acceptance checklist. The reports below are historical; the current resource sheet supersedes the earlier sheep artwork.

## November 18, 2026: unlimited bank, AI, artwork, and playback overhaul

Previous iPhone/CI successes are user-reported baseline results. They do not validate this revision's SwiftUI/SpriteKit changes.

| Executed in Windows | Result |
| --- | --- |
| `swift test` (Swift 6.4.2) | **54 XCTest tests passed, 0 failures** |
| 1,000 full simulations, seeds 1–1000 | **1,000 completed; 0 stalls/failures; 0 illegal actions**; mean 78.628 turns |
| 300-game mixed-difficulty benchmark, seeds 10001–10300 | **300 completed; 0 stalls/failures; 0 illegal actions**; mean 72.62 turns |
| Benchmark wins (300 seats per difficulty) | Easy 8, Medium 102, Hard 190; evidence for this batch, not a guarantee of optimal strategy |
| Python CI helper tests | **23 passed** (including two-size ARM64 selection) |
| Structural checks / Swift grammar parsing | Passed; **not** SwiftUI/SpriteKit compiler type-checking |
| Original resource SVGs | Rendered and visually inspected at 80px and 24px; preview in `Docs/ResourceArtwork.png` |
| Workflow YAML / project / diff checks | Validated locally; unsigned IPA workflow and bundle identifier preserved |

The 11 new core tests cover unlimited bank exchanges beyond 19 cards, insufficient spending, negative/overflow rejection, version 1 migration, idempotent proposal/acceptance delivery including save/resume, stale proposal/revision rejection, strategic AI needs, remembered rejected offers, ready-build preference, near-winner/port decisions, waiting for natural production, trade perspectives, queue deduplication, equal seeded outcomes at all four speeds, and concealed theft identities. Three previous finite-bank expectations were replaced with full production/Plenty expectations; the remaining prior rules tests still run.

The original generic unsigned simulator build remains. CI now also runs the UI suite on a second eligible ARM64 iPhone display class (standard/SE versus Plus/Max), retaining architecture flags, isolated DerivedData, failing error statuses, and both result bundles. Added UI cases cover one All-terms panel, updated names/artwork screenshots, inline red confirmation without system popup, four snapping speed positions, dice/result/delta presentation, completion at each speed, touch gestures, rotation, and existing trade/save behavior.

**Not executed here:** Xcode compilation, SVG asset-catalog compilation, simulator tests, actual two-size screenshots, device rotation/gesture acceptance, visual green-pulse/color checks, or new IPA installation. These remain required after pushing. No macOS runner or simulator is available in this Windows workspace. The existing IPA workflow will build the updated native app when pushed; no claim of a successful device build is made.

See `Docs/OVERHAUL.md` for implementation files, timing/migration details, and device acceptance steps. Historical reports follow.


## November 18, 2026: trading and board layout

User-reported baseline: installed on a physical iPhone; all 12 Phase 1 checks passed, including setup, board rendering, initial settlements/roads, AI placement, and save/resume. This validates the previous build, not the changes in this section.

Windows validation: all **43 core XCTest tests passed** (all 33 existing tests plus 10 broadcast-trading tests). Coverage includes multiple acceptances without movement, exactly one final exchange, duplicate/unauthorized/early commands, counteroffers without altering other recipients' terms, insufficient resources at response and completion, AI refusal of unaffordable acceptance, save/resume during collection/selection, legacy save decoding, and malformed saved proposals. A fresh **100-game simulation** (seeds 22001–22100) completed with **zero stalls/failures and zero illegal actions**. All **21 Python CI helper tests passed**. All 74,838 structural/Swift grammar assertions across 21 Swift files passed; these do not type-check SwiftUI or SpriteKit.

Added simulator tests for grey/disabled acceptance and missing resources, choosing one response and resuming, All as the default, and board dimensions after menus close in both orientations. They attach screenshots to the existing `.xcresult` artifact. Test fixtures are Debug-only, use a separate save directory, and do not alter real matches.

**The revised iOS application has not been built or simulator-tested in this Windows environment.** Existing CI and unsigned IPA workflows remain enabled and unchanged. Fresh macOS CI build/UI results and physical-device visual acceptance remain required. Screenshots are captured by the simulator tests when executed; no new app screenshots have been fabricated locally.


## Follow-up: unsigned physical-iPhone IPA

The user now reports successful GitHub Actions simulator builds and simulator UI tests following the architecture fix below. These remote results were not independently inspected in this workspace.

Added a separate unsigned Release iphoneos/arm64 workflow, Payload packaging validation, stable project-specific app identity, and Windows installation instructions. Existing simulator/Linux CI and game sources are unchanged. Project regeneration changes only the four app/UI-test bundle-identifier settings.

Local validation: all 33 Swift XCTest tests passed again on Windows; 21 Python helper tests passed (10 simulator selection and 11 packaging/identity cases); 64,365 structural/grammar assertions passed across 20 Swift files; workflow YAML/settings/artifact checks and deterministic project generation passed. Packaging tests use synthetic Mach-O fixtures, not a compiled iPhone app. Existing simulation code and CI commands are unchanged; simulation batches were not rerun for this packaging change.

**The physical-device Xcode build, actual IPA installation, and physical-device gameplay remain unverified.** Run the new workflow, then follow WINDOWS_IPHONE_INSTALL.md. No signing secrets or paid membership are configured.

## Historical follow-up: simulator architecture mismatch

The user reports that GitHub Actions on an ARM64 macOS runner with Xcode 16.4 successfully built the unsigned iOS simulator app and passed all 33 core XCTest tests. The UI test build then failed because an arm64 `HexfrontierCore.o` was linked into an x86_64 target. Those remote results are user-reported; the complete downloaded logs were not attached here.

The fix explicitly sets the test destination's `arch=arm64`, `ARCHS=arm64`, and `ONLY_ACTIVE_ARCH=YES`, and separates generic/test DerivedData directories. Selection now requires an installed, available iOS 17+ iPhone and an eligible ARM64 destination advertised by the selected Xcode. The project and generator contain no conflicting architecture settings and were not regenerated. Linux simulations, core tests, signing-free builds, real UI test execution, `pipefail`, and failure artifact uploads remain enabled.

Local validation for this follow-up: 10 Python selector regression tests passed, covering dual-architecture IDs, x86-only rejection, unavailable/missing runtimes, incompatible newer runtimes, deployment minimum, iPhone filtering and deterministic preference. Workflow syntax and repository checks are also validated locally. **The fixed workflow has not yet executed in GitHub Actions; simulator UI tests are not claimed to pass.**

## Original implementation validation

Date: November 17, 2026. Platform: Windows x64. Toolchain: Swift 6.4.2, MSVC 14.51, Windows SDK 10.0.26100.

## Executed successfully

| Check | Actual result |
| --- | --- |
| Native Swift package debug build | Passed on Windows |
| `swift test` | 33 XCTest tests, 0 failures |
| Release simulation executable | Built and ran on Windows |
| Seeds 1–1000, five rotating configurations | 1,000 completed; 0 stalled; 0 illegal actions |
| Seeds 10001–10300, mixed-difficulty benchmark | 300 completed; 0 stalled; 0 illegal actions |
| Separate-process replay of seeds 1–1000 | 1,000 matching gameplay summaries, excluding wall-clock duration |
| Swift frontend syntax-only parse of iOS/UI-test sources | Passed; **not Apple-framework type checking** |
| Repository structural checker | Passed: Xcode source/target references, scheme XML, assets, package isolation and independent board audit |

The XCTest suite includes 250 balanced-board seeds, 100 variable-board seeds, RNG boundaries/distribution sanity, setup for three/four players, costs, connectivity/distance, city replacement, ports, player trades/counters, all card types and key timing rules, seven/robber/theft, production shortages, loop/branch/block/tie/transfer road scenarios, Largest Army tie retention, immediate hidden-card victory, rejected-command atomicity, persistence and future-RNG round trips, privacy-boundary behavior, and full-game smoke tests for all three difficulties.

The package uses XCTest. A trailing Swift Testing message saying “0 tests” refers to that separate runner and does not replace the preceding 33-test XCTest result.

## Simulation evidence

Raw game records are in [windows-games-1000.json](Docs/Validation/windows-games-1000.json), [windows-benchmark-300.json](Docs/Validation/windows-benchmark-300.json), and [windows-replay-1000.json](Docs/Validation/windows-replay-1000.json). The [summary](Docs/Validation/summary.json) records exact timings, aggregates and SHA-256 hashes of the tested core/simulator source. [XCTest output](Docs/Validation/windows-xctest.txt) lists executed cases. The independent replay comparison checks seed, configuration, winner, turn count, action count, every final score, and failure status.

The 1,000-game batch rotates equally through Easy-only, Medium-only, Hard-only, three-player mixed, and four-player mixed configurations. Mean length: **68.282 turns**. Mean final score across all seats: **7.2821875**. Win totals are Easy 206, Medium 338, Hard 456; Hard occupies 1,200 seats versus 1,000 each for Easy/Medium, so these raw win totals are not a fair standalone strength comparison.

The separate 300-game benchmark gives each difficulty 300 seats and alternates Hard/Easy positions against Medium. Results: **Hard 153 (51%), Medium 141 (47%), Easy 6 (2%)**. Mean length: **63.1567 turns**. It supports Hard being stronger than Easy in this sample. It does not establish a significant advantage over Medium, and it is not a substitute for paired layouts and all seat permutations.

Timing is wall-clock time, not CPU time. The development environment suspended some runs, producing large wall-clock outliers; raw timings are preserved rather than adjusted. Use the median cautiously, and never use these desktop durations as evidence of iPhone frame rate or battery performance.

## Failures encountered and corrected

1. Swift was initially absent. Installed the official Swift 6.4.2 toolchain through WinGet, including its Python 3.10 prerequisite.
2. Initial compilation could not find `stdlib.h`: MSVC existed but Windows SDK headers were missing. Installed Windows SDK 10.0.26100 and added a current-session Visual Studio/Swift environment helper.
3. The first source compile rejected synthesized `GameState: Equatable` because `SeededRandom` lacked conformance. Added that conformance and reran successfully.
4. Source review found an initializer closure that captured partially initialized state; changed it to capture the local starting-player value before compilation.
5. Source review found that bot-accepted human trades were omitted from human statistics. Added structured trade-participant metadata and a regression assertion. Core tests were rerun afterward.
6. Source review found a canceled AI task could remain installed across a rematch. Cleared the task reference and busy state when starting a new match. This app-layer fix is syntax checked, pending iOS runtime validation.
7. Repeated batches exposed a few differing final scores despite identical seeds, winners and turn counts. AI production estimates had summed floating-point values in randomized dictionary order. Sorted building IDs before accumulation and added an insertion-order regression test, then reran validation.
8. An unfunded offer correctly failed acceptance, but its direct-action list still included Accept. Filtered that action out and added a regression assertion. Repeated the final test and simulation checks afterward.

Windows emitted a recoverable toolchain `wchar_t` module warning on the first successful build, and a `.build/debug`/`.build/release` convenience symlink warning. The commands still exited successfully. Enabling Developer Mode may resolve the symlink warning. No source warning was suppressed to obtain a pass.

## Original local-validation limits (before the user-reported CI run above)

- **No macOS Xcode build has run. Do not claim the iOS application compiles.**
- No iOS simulator launch, UI test execution, physical-device test, signing or installation.
- Linux CI has been configured but not executed in this workspace.
- No GitHub remote was configured, so the committed workflow has not been triggered remotely.
- No visual layout, VoiceOver, Dynamic Type, touch responsiveness, frame-rate or battery acceptance on an actual Apple device.
- The tests are substantial but not exhaustive coverage of every requested edge case. A complete independent rules audit remains outstanding.
- No claim of production readiness or absence of all game-breaking bugs follows from these results.

## Reproduce

```powershell
. .\Scripts\Enter-SwiftEnvironment.ps1
swift test
swift run -c release hexfrontier-sim --games 1000 --seed 1 --output simulation-results.json
swift run -c release hexfrontier-sim --games 300 --seed 10001 --benchmark --output benchmark-results.json
python Scripts/summarize_simulations.py simulation-results.json
```

See README.md for toolchain installation and the exact unsigned `xcodebuild` command. GitHub Actions uploads failing logs and simulator `.xcresult` bundles instead of converting failures to passes.

# Gameplay, AI, artwork, and playback overhaul

This modifies the existing native app. The bundle ID stays `io.github.whotookdielon.hexfrontier`. The unsigned device IPA workflow is unchanged. Xcode project regeneration only adds the new shared artwork-view source to the app target; the existing portrait and both landscape settings remain.

## Implementation files

| Files | Changes |
| --- | --- |
| `Sources/HexfrontierCore/Models.swift`, `GameState.swift`, `GameEngine.swift` | Explicit unlimited bank, nonnegative personal inventory checks, unchanged costs, full production/Plenty, structured public events, stable proposal IDs, command/revision/proposal checks, trade-attempt memory |
| `Sources/HexfrontierCore/Persistence.swift` | v1 → v2 migration; ignore former finite bank, preserve hands/RNG/board/trades, rename old journal resources |
| `Sources/HexfrontierCore/AI.swift` | Concrete build-plan deficits, ready-build preference, production/value/threat checks, bank preference, attempt cooldowns, less aggressive countering |
| `Sources/HexfrontierCore/Playback.swift` | Presentation-only speed settings, public event batches, viewer-only hand deltas, deduplicated queue, trade perspectives |
| `Hexfrontier/Persistence/GameStore.swift` | Persist before playback; one event batch at a time; input/AI gates; cancellable speed-aware pauses; visible state aligned with dice resolution; legacy speed migration |
| `Hexfrontier/Rendering/BoardScene.swift` | Green number-token rings, distinct red blocked markers, actual piece appearance, robber motion, concealed card backs, shared resource textures, icon ports, camera preservation and zoom-aware details |
| `Hexfrontier/Views/GameView.swift` | Landscape side controls, turn/action banner, dice/result HUD, single All proposal, signed incoming/counter terms, grey unaffordable acceptance, inline red end-turn confirmation, build-cost/port panels |
| `Hexfrontier/Views/ResourceArtwork.swift`, `Theme.swift`, `RootView.swift` | Shared vector icons/cost rows, signed hand changes, four-position speed slider, updated names/rules, compact styling |
| `Hexfrontier/Assets.xcassets/resource-*.imageset/` | Five original SVG assets: wood, brick, cream sheep, golden wheat, ore |
| `HexfrontierUITests/HexfrontierUITests.swift` | Existing regressions plus inline confirmation, speed settings/playback, artwork/delta screenshots, deduplicated trade terms, touch and rotation cases |
| `Tests/HexfrontierCoreTests/OverhaulTests.swift` | 11 new rules, trading, AI, migration, privacy, and timing-independence tests |
| Other core test fixtures / production tests | Removed finite-bank bookkeeping and replaced shortage expectations with full production |
| `.github/workflows/ci.yml`, `Scripts/select_simulator.py`, selector tests | Preserve original build/test steps and add a second eligible iPhone display class with ARM64 and isolated build products |
| `README.md`, `RULES.md`, `DEVELOPMENT_STATUS.md`, `TEST_REPORT.md`, `PHASE_2_VALIDATION.md` | Rules difference, delivered behavior, actual results, and remaining acceptance |

## Rules and trade safety

The bank is `BankSupply.unlimited`, with no card count to exhaust. Hand counts remain ordinary nonnegative integers: bank exchanges and production create resources, purchases/discards remove them, and player exchanges transfer only owned resources. Machine-integer overflow rejects the transaction rather than granting resources. Piece supply, development deck, robber, awards, costs, and victory remain unchanged.

All has one terms panel, one response per rival, and a single completion choice. Repeated accepted terms are not rendered as separate offers; only differing counter terms need their own comparison. The earlier duplication came from presenting the original terms in every accepted response and echoing the event beside the response controls. Those redundant presentations were removed. Duplicate commands are separately protected by engine receipts, revision checks, and proposal IDs; UI callbacks include the revision/identity they displayed.

Easy uses a longer offer cooldown and does not counter. Medium/Hard require a valuable missing resource for a concrete next purchase. Hard is more willing to wait for strong natural production. All levels prefer ready builds, avoid near-winning recipients, and avoid repeating recently attempted terms. No private rival hand is passed to the AI.

## Playback and persistence

| Speed | Action pause | Dice roll + result/highlight interval |
| --- | --- | --- |
| Slow | 2.70 s | 2.70 + 5.10 s |
| Normal (default) | 1.35 s | 1.35 + 2.55 s |
| Fast | 0.45 s (former Normal baseline) | 0.45 + 0.85 s |
| Instant | No decorative wait; yield between commands | Immediate final result |

Public production/award events can add their own readable interval. These timings never enter the engine, AI, or seeded RNG. Live changes are read every short playback slice. System/app Reduce Motion removes motion while preserving information. Original Fast preferences migrate to Instant; the former Normal preference now uses the slower new Normal default.

The authoritative state is saved before presentation. Subsequent AI actions and human commands wait until playback ends; scenes deduplicate event IDs. Pausing cancels transient animation but retains every committed event in the journal and every pending decision in the save. Resume does not replay a transaction. Concealed theft resources and newly drawn development identities are never put in public events; only the viewing player's own hand delta is exposed.

Version 2 reads previous version 1 saves from the existing save path. Keep the same Apple Account and signed bundle ID when installing over the current app. Older builds do not support newly written version 2 saves.

## Artwork review

![Original vector artwork at large and compact sizes](ResourceArtwork.png)

This is an actual SVG-rendering review sheet, not a screenshot of the iOS app. The same asset names are used by SwiftUI and SpriteKit. iOS asset compilation and final in-game clarity must still be verified by Xcode/device testing.

## Required remote/device acceptance

1. Push and require both the generic unsigned simulator build and both ARM64 simulator test runs to succeed. The selector fails clearly if a second eligible display class is unavailable; install a matching simulator instead of skipping tests.
2. Inspect attachments in both `UITests.xcresult` and `UITests-Secondary.xcresult`, uploaded under `xcode-build-and-tests`. No updated simulator screenshots exist until CI executes.
3. Download the new unsigned IPA and install over the existing app. Continue an old save; verify hand, board, awards, current decision, and pending trades.
4. At each speed, watch human/bot rolls, green number circles, the separate blocked marker, signed deltas, roads/cities, robber, and card backs. Switch speed mid-roll, pause/resume, and ensure one action is executed once. Check that Instant leaves a final announcement and a complete journal.
5. Compare the sheep/wheat at normal phone zoom and in trade/build panels. Check icon ports and their coastal endpoints, plus the accessible Ports list.
6. Send All and individual proposals, reject/counter/accept, and rapidly double-tap a choice. Verify only one exchange and correct Give/Receive signs; unaffordable acceptance stays grey and shows the shortfall.
7. Rotate during rolling, placement, trading, and a manually zoomed/panned board. Check standard and large iPhones, safe areas, large text, menus/setup/results, single-line compact widgets, and camera reset.
8. Tap End Turn once: same-size red **Are you sure?**, no popup and no turn advance. Change another game state or open a menu: confirmation resets. Confirm twice: exactly one turn ends.

Windows validation results are in `TEST_REPORT.md`. Actual iOS compilation, two-size simulator execution, device visual/motion approval, and updated IPA installation remain pending. No claim of those successes follows from grammar checks or the vector preview.

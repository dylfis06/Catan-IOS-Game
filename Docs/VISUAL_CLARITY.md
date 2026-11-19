# Resource, placement, trade, and terrain update

Implemented November 19, 2026. Native SwiftUI/SpriteKit remains unchanged as the architecture. Bundle identifier `io.github.whotookdielon.hexfrontier`, saved-game schema, gameplay rules, AI, unlimited bank, event playback, and both GitHub Actions workflows are preserved. No Xcode project regeneration was necessary: existing UI source files and asset catalogs are already included; SwiftPM discovers the new core source automatically.

## Artwork

Five original, transparent, simply shaded icons: exactly three stacked logs with cut ends, three terracotta bricks, a cream-white wool bundle without an animal, one golden wheat stalk, and one large plus one small gray rock. Shared asset names preserve usage in resource bars, trades, costs, cards, ports, gain/loss indicators, and the field guide.

![Resource artwork at 48 and 24 pixels](ResourceArtwork.png)

Terrain is separate from inventory artwork: forest trees/path; rounded clay hills; angular gray peaks; cultivated wheat rows; open meadow with grass and flowers; sandy dunes and sparse rocks. SVGs clip to the pointy hex boundary. SpriteKit caches at most six terrain textures and draws one terrain sprite per hex (19 on the standard board). No terrain generation occurs per frame. Tokens and pieces are drawn above terrain, with placement overlays above the board. This bounded rendering design still needs physical-device performance testing.

![Terrain asset review with mock tokens](TerrainArtwork.png)

These are rendered asset review sheets, not app screenshots. Regenerate SVGs with `python Scripts/generate_resource_art.py`. Optional preview generation uses `python -m pip install --target .validation-tools resvg-py` then `python Scripts/render_art_previews.py`. Neither the app nor CI requires the preview renderer.

## Placement

`PlacementPreview` filters the engine's legal actions; it cannot invent legal positions or spend resources. All placement types share the same SpriteKit overlay. Roads highlight their full graph segment; settlements and cities highlight their graph vertex. Unselected nodes smoothly fade between 35% and 85% over one second. The selected node removes its keyed pulse action, becomes opaque, and receives a stronger outline. Selecting another node restores the previous pulse without restarting untouched nodes.

The overlay uses the same world coordinates as the board, so pan/zoom/rotation preserve alignment. Hit tests use distances to vertices or full road segments and a minimum 44-point target diameter. Reduce Motion disables the pulse. Legal-set changes rebuild the overlay; exit/cancel/commit removes actions and nodes. The camera is preserved across selection changes.

Confirm passes through existing revision/idempotency guards and engine validation, then the normal event-driven placement animation. Cancel only exits the visual tool and does not spend cards or skip mandatory rules. Setup, robber, and free-road phases expose **Choose placement** to resume; the existing **Finish roads** action remains governed by the engine.

## Trade equations

`InventoryProjection` computes `current − give + receive` with overflow checking. Zero draft quantities show only current inventory. Give rows are red with a minus sign; receive rows are green with a plus sign. The UI reads the live human hand and uses `TradePerspective` for incoming offers and counters. A negative projection explains an unaffordable incoming offer while Accept remains disabled by engine legality.

The 44-point plus/minus controls prevent negative drafts and stop outgoing increases at live inventory. The subsequent menu usability update uses one horizontal row, a fixed identity width, a flexible monospaced equation field, and an 88-point control group anchored to the right. Draft changes never mutate the authoritative hand. Nonempty, two-sided, disjoint, affordable offers are required, and commit revalidates the live revision and rules. All proposals retain one original terms panel and one selectable transaction.

## Changed files

- `Sources/HexfrontierCore/VisualPreviews.swift`: platform-independent placement presentation and inventory calculations.
- `Tests/HexfrontierCoreTests/VisualPreviewTests.swift`: eight core regression tests.
- `Hexfrontier/Rendering/BoardScene.swift`: reusable placement overlays, road hit testing, cached terrain textures.
- `Hexfrontier/Views/GameView.swift`: placement lifecycle and live trade editors/previews.
- `Hexfrontier/Views/ResourceArtwork.swift`: equations, bounded controls, shared trade summaries.
- `Hexfrontier/Views/RootView.swift`: shared resource legend in help.
- `Hexfrontier/Persistence/GameStore.swift`: debug-only deterministic setup UI fixture.
- `HexfrontierUITests/HexfrontierUITests.swift`: trade/placement UI tests and updated screenshot names.
- `Hexfrontier/Assets.xcassets/resource-*.imageset`: five replacement resource vectors and manifests.
- `Hexfrontier/Assets.xcassets/terrain-*.imageset`: six new terrain vectors and manifests.
- `Scripts/generate_resource_art.py`, `Scripts/render_art_previews.py`: artwork sources and optional preview tool.
- `Docs/ResourceArtwork.png`, `Docs/TerrainArtwork.png`, this document, `README.md`, `DEVELOPMENT_STATUS.md`, `TEST_REPORT.md`: previews and documentation.

## Remaining iOS acceptance

Run the existing CI workflow after pushing. Inspect both simulator result bundles, including the new screenshots; do not treat a successful generic simulator build as UI-test success. The unsigned IPA workflow remains available for the subsequent physical-iPhone build and Sideloadly installation.

- Check all five icons at actual display sizes in the hand, trade, build/card menus, ports, help, and resource deltas.
- Observe all legal targets pulsing; select two locations in succession and check only the current selection stays opaque. Repeat for setup, paid settlement/road, city, and Road Building free roads.
- Confirm once and verify one placement/cost; cancel and verify no spending or leftover pulse. Check Reduce Motion and navigation away/resume.
- Pan, pinch, and rotate while selecting; tap the ends and middle of road segments. Inspect the small and large configured iPhone display classes.
- Exercise zero/one/multiple resource trade quantities, repeated plus/minus, incoming unaffordable offers, counters, and All responses. Verify previews leave the hand untouched until acceptance.
- Inspect terrain clipping and token/piece/port readability at minimum/maximum zoom. Profile frame pacing and memory on a physical iPhone through several turns and repeated placement sessions.

Actual local results and explicit platform limitations are in `TEST_REPORT.md`.

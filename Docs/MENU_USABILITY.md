# Final menu usability changes

This update changes three existing SwiftUI files and the existing UI test file. It does not change game mechanics, artwork, AI, persistence schema, bundle identifier, or CI/IPA workflows.

## Trading rows — ResourceArtwork.swift

`TradeQuantityRow` now uses the same horizontal layout for every resource: 76-point identity field, flexible right-aligned monospaced equation, and an 88-point control group containing two minimum 44-point buttons. The entire row fills the available width, anchoring every control pair to the right. Equations stay on one line with limited scaling for narrow widths. The previous content-sized layout and two-row fallback were removed. All live-inventory bounds and projection calculations are preserved.

## Decision presentation — GameView.swift

Automatic presentation remembers a decision key composed of phase, revision, and deciding player. Repeated playback/view updates for the same decision cannot reopen it after dismissal. A new decision revision can still present normally. Explicit Review trade remains available, and entering the game again restores an unresolved decision from the saved state.

Done and interactive sheet dismissal share `closeSheet()`: clear the sheet, counteroffer-editor flag, and temporary draft quantities, while recording the dismissed decision. They send no engine command and neither accept/decline nor cancel a pending trade. The authoritative trade remains saved until an explicit legal action resolves it.

Incoming offers have an expanded-only large detent. Offer terms, inventory equations, affordability explanation, and optional counteroffer editor occupy a scroll view. Accept, Decline, and Counteroffer stay outside that scroll view in a bottom safe-area inset. Counteroffer toggles its editor without hiding the primary actions. Acceptance/decline/counter submission retains live revision and trade-ID guards; successful commitment closes the presentation. The existing engine and AI scheduling still stop for human decisions.

## New Game — RootView.swift

Setup owns its toolbar instead of inheriting the generic dismiss-only Done. Done validates the optional UInt64 seed and starts the game with the selected player count, difficulties, seed, and board mode. Player color is committed only on successful creation. Existing playback settings remain applied. A synchronous `starting` guard prevents repeated creation; failures leave setup open for retry. Invalid seeds disable Done and display correction text.

The accessible top-left X dismisses setup without calling the game creation path. The existing confirmation before configuring a replacement remains in place. Selecting a different color then cancelling no longer changes the saved game's displayed color. No second Start button is required.

## Validation

Windows: 62 Swift tests, 23 CI helper tests, 1,000 simulations, and the 300-game AI benchmark passed. Structural/grammar and whitespace checks passed. These are not Xcode compilation or visual-runtime results.

`HexfrontierUITests.swift` adds alignment, dismissal/pending-resume, and New Game cancel/validation coverage, and strengthens incoming action-visibility checks in portrait and landscape. Tests have not run on a simulator for this revision. Push to run the existing GitHub Actions workflow; inspect both iPhone-size result bundles before installing the updated unsigned IPA.

Physical-device checks still required:

- Compare all five plus/minus columns with zero, small, and large quantities in both orientations.
- Receive affordable/unaffordable offers; confirm primary actions are visible without dragging or scrolling, including counteroffer editing.
- Dismiss a pending trade with Done, rotate, reopen Review trade, and save/resume. Confirm no resources move until explicit acceptance.
- Resolve individual/All trades; close any review and verify no obsolete window or duplicate exchange appears.
- Configure three/four players, different difficulties, piece colors, board modes, and a numeric seed; Done should apply each selection. Tap Done rapidly and verify only one new match.
- Cancel configuration after changing options; Continue must restore the previous expedition. Verify invalid seed feedback and replacement confirmation.

Detailed actual results are recorded in `TEST_REPORT.md`.

# Trading and board layout acceptance

For the subsequent unlimited-bank/playback/artwork overhaul, also complete [the current acceptance checklist](Docs/OVERHAUL.md).

The previous version passed the user's 12 physical-iPhone Phase 1 checks. Repeat these checks on the new revision; previous results do not validate the new interface.

## Automated checks

```powershell
. .\Scripts\Enter-SwiftEnvironment.ps1
swift test
python -m unittest discover -s Scripts/tests -p 'test_*.py' -v
```

Push to run the existing CI: Linux tests/simulations, unsigned simulator build, and real ARM64 simulator UI tests. No tests are disabled or replaced. The separate Unsigned iPhone IPA workflow produces the device artifact. This revision has not yet completed macOS CI.

The UI tests attach **Board portrait**, **Board landscape**, **Unaffordable trade**, and **All trade responses** screenshots to `TestResults/UITests.xcresult` in the `xcode-build-and-tests` artifact. Inspect that result bundle on a Mac or supply exported screenshots for visual review. Screenshots are actual simulator captures only after the tests run; no Windows mockup is offered as evidence of iOS rendering.

## On your iPhone

Install over the existing app with the same Apple Account and effective bundle identifier, following [the Windows guide](WINDOWS_IPHONE_INSTALL.md). Do not uninstall your existing save.

1. Continue the existing saved game. Confirm buildings, roads, hand, and whose decision it is survived the update.
2. In portrait and landscape, inspect player chips, hand quantities, Build/Trade/Cards, roll/end-turn controls, pause, and options. Compact text stays on one line. Scroll the player chips for long names; tap them for full details and awards.
3. Repeat with larger system text. Check tap targets and screen edges, especially the home indicator and camera cutout. Confirm quantities remain readable and controls do not overlap.
4. Pinch, pan, reset camera, and select a legal board location. Confirm/Cancel and the Locations alternative must still work. Open/close menus and confirm the board does not remain smaller afterward.
5. Open Trade. Confirm All is selected by default; also select an individual rival and complete a normal trade/counteroffer.
6. Offer to All. Check that every rival is listed once, excluding you. Accepted/Declined/Countered replies must show separately. Your hand must remain unchanged while replies arrive.
7. With multiple acceptances, choose one rival. Exactly one exchange occurs; all other responses close. Repeated taps must not exchange resources again.
8. Try an unaffordable incoming offer/counteroffer. Accept must be grey and untappable, missing quantities must be shown, and Decline must work. Counteroffer remains available within the existing limit.
9. Pause/resume while replies are pending and while choosing among completed replies. Terms and responses must survive, with no automatic duplicate exchange.
10. Exercise discard, robber victim selection, Monopoly, Plenty, free roads, development cards, journal, settings, victory results, and rematch. Larger decisions live in dismissible sheets; dismissing one leaves a visible button to reopen it.

Record iPhone model, iOS version, orientation, text size, build number, exact steps, and screenshots for any failure. Actual macOS compilation, simulator execution, and device layout acceptance remain required before claiming this revision passes.

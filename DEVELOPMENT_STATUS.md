# Development status

## Current overhaul

Implemented: unlimited bank and v1 save migration; stable/idempotent trade commands; single All proposal with signed terms; goal-driven AI trading/cooldowns; centralized four-speed event playback; turn/dice/action announcements; green production tokens; resource deltas; simple shared resource vectors, six cached terrain illustrations, unified placement pulses, and live trade inventory equations; icon ports; inline red End Turn confirmation; landscape side controls and camera preservation. Original bundle identifier, native frameworks, game features, unsigned IPA, core tests and Linux simulations remain.

Local tests/simulations are recorded in TEST_REPORT.md. The new Xcode build, two-size simulator tests, screenshot review, and physical-iPhone acceptance are **pending**. Source implementation is not a claim of visual polish or verified iOS compilation.


This is an implementation milestone, not a completed production release. A checkbox for source implementation does not imply a successful Xcode build or device acceptance. Consult TEST_REPORT.md for executed checks.

## Phase 1 — Foundation

- [x] Native Xcode project, shared scheme, iOS 17 settings, original app icon
- [x] Cross-platform Swift package; no UI imports in engine/AI/simulator
- [x] Exact axial/lattice board topology, neighbors, ports, deterministic generation
- [x] Models, resource costs/supply, seeded RNG, explicit phases and transactional commands
- [x] Foundation XCTest source and structural validation script
- [x] User reports successful macOS CI simulator build and UI tests
- [x] User reports successful physical-iPhone installation and all 12 Phase 1 tests
- [ ] Validate the subsequent trading/layout revision in macOS CI and on iPhone

## Phase 2 — Complete gameplay

- [x] Snake setup and starting resource allocation
- [x] Unlimited-bank production; unchanged personal costs and ownership checks
- [x] Roads, settlements, cities, connection and piece limits
- [x] All five development-card types and timing restrictions
- [x] Seven discards, robber movement, victim selection and random theft
- [x] Bank/port trading, domestic offers, accept/reject/counter, bounded negotiation
- [x] Longest-trail search and road/army scoring
- [x] Public/private scores and active-turn-only immediate victory
- [ ] Exhaustive rules audit and all listed edge-case test scenarios

## Phase 3 — AI

- [x] Explicit public/own-information observation boundary
- [x] Three distinct policies, opening evaluation, goals, bank/domestic trades
- [x] Route search, discard priorities, robber strategy, card handling
- [x] Hard road-award evaluation and bounded economic lookahead
- [x] Reproducible simulation CLI, action cap, failure saves and benchmark output
- [x] 1,000 completed seeded games, zero stalls and zero illegal actions on Windows
- [x] 1,000 separate-process replay summaries match after deterministic floating-point accumulation fix
- [x] 300-game mixed benchmark: Hard 190 wins, Medium 102, Easy 8; Hard/Easy seats alternated
- [ ] Probabilistic opponent modeling, refined race risks and deeper planning

## Phase 4 — iOS interface

- [x] Native menu, setup, HUD, board, legal location selection and confirmation
- [x] Build, trade, cards, discard, robber, victim and counteroffer interfaces
- [x] Human versus two/three independently configured bots
- [x] Win screen with score breakdown, rematch and menu
- [x] Main-actor coordination and background immutable AI decisions
- [ ] Compile and exercise every screen/phase in an iOS simulator

## Phase 5 — Visual polish

- [x] Original procedural terrain motifs, sea contours, coast borders, port labels
- [x] Distinct road/house/city pieces and numbered player badges
- [x] Token pips, camera zoom/pan/reset, legal placement highlights
- [x] Cohesive ocean/parchment/gold SwiftUI styling and resource cards
- [ ] Final illustrated art pass and premium visual/device review
- [x] Initial construction bursts, production-token pulses, robber travel, event glyphs and victory bursts
- [x] Queued dice, production-token, signed resource, piece and hidden-card playback
- [ ] Final visual/motion acceptance on iPhone
- [x] Original synthesized sound cues, sound volume and mute
- [ ] Background music and music volume
- [x] Human player color selection

## Phase 6 — Reliability

- [x] Atomic versioned Codable save; preserve existing state on rejected action/write failure
- [x] Resume mandatory decisions and AI turns; replacement warning for unfinished matches
- [x] Preferences, completed-match statistics and original field guide
- [x] Reduced-motion setting, system Reduce Motion, high contrast, textual location choices
- [x] Linux and unsigned macOS simulator CI, UI smoke-test source, diagnostic artifacts
- [x] Windows Swift 6.4.2: 54 XCTest tests passed; simulation/benchmark outcomes reviewed
- [ ] Execute Linux CI and macOS simulator CI after pushing to a configured GitHub remote
- [ ] Extensive UI automation, accessible-board/device-layout QA, performance/battery measurements
- [ ] Guided interactive tutorial
- [ ] macOS signing, physical-device testing and release acceptance

# Hexfrontier browser and multiplayer architecture

## Repository inspection and boundary

The root Swift package has no dependencies. HexfrontierCore contains Codable board/state/save models, transactional GameEngine.apply, public legal actions, deterministic private RNG and server-reusable AI. GameAction is not Codable, so a bounded explicit network adapter is required. SaveData version 2 validates and migrates old saves. The native SwiftUI/SpriteKit client, asset catalog and existing iOS workflows stay in place. The original SVG resource and terrain assets can be copied to the web build.

The unlimited bank, ten-point victory, individual/All trade state machine and counteroffer safeguards remain engine rules. The browser never calculates legality or rolls authoritative dice.

```mermaid
flowchart LR
  Browser[React / PixiJS PWA] -->|same-origin HTTPS / WSS| Vapor
  Vapor -->|authenticated commands| Room[one Swift actor per room]
  Room --> Core[HexfrontierCore]
  Room -->|persist before publish| DB[(PostgreSQL)]
  Room -->|seat-filtered snapshots| Browser
  Native[Existing iOS client] --> Core
```

## Implementation plan

1. Add a dependency-free HexfrontierMultiplayer module to the root package: strict action DTOs, filtered views, lobby/session state, actor serialization, durable action receipts and tests on Windows.
2. Add a separate Vapor package importing that module. Store versioned room documents (including private engine state) in PostgreSQL through Fluent migrations and compare-and-swap transactions. Never expose those documents as responses.
3. Build React/TypeScript/Vite and PixiJS 8 around the filtered protocol. Reuse SVGs and implement every engine action, including pending human decisions and All-trade selection.
4. Add same-origin cookie authentication, reconnect snapshots, WebSocket fan-out, bounded input/rates/connections and server-side AI scheduling. Anonymous room codes invite new seats, never authenticate existing seats.
5. Add PWA static caching, responsive controls, browser tests and Docker/CI deployment assets.

## Concurrency, privacy and recovery

Each room serializes mutations and waits for durable storage before publishing. Commands carry a UUID and expected room sequence; receipts live with the state. A repeated receipt returns current state without running the engine again. Conflicting/stale commands require sync. While an async commit is in flight the room rejects concurrent mutation with a retryable busy error, preventing actor reentrancy from losing updates. AI computation runs off the HTTP event loop and uses the same commit boundary.

Player views contain their own hand/cards, public board/pieces/scores, opponents' counts, public history and their legal actions. RNG, deck order, session hashes and opponents' exact hands/cards never cross that boundary. Reconnection sends the latest full filtered view; cosmetic playback may be skipped without skipping game commands.

The private beta runs one server replica. Database revision checks reject competing writers; multiple replicas and distributed socket fan-out are outside this deployment topology. Persistent room documents retain unresolved trades/discards across restart. Humans are waited for rather than silently replaced. Host bot replacement is explicit and documented. No public spectators/chat/ranked matchmaking.

## Deployment boundary

Separate Compose project, internal PostgreSQL, web reverse proxy, optional Cloudflare Tunnel. Configuration uses environment variables. No existing Proxmox/container/proxy/tunnel configuration will be changed by this implementation. Deployment and physical-device acceptance require separate real-environment verification.

# Multiplayer protocol version 1

Use one HTTPS origin for browser assets, `/api/`, and `/ws`. Requests that create or mutate state and WebSocket upgrades require an Origin header that exactly matches one of the configured PUBLIC_ORIGIN values (comma-separated). JSON request bodies and WebSocket frames are limited to 16 KiB. Binary socket messages are rejected.

| Endpoint | Purpose |
| --- | --- |
| GET /api/health | Database-backed readiness |
| POST /api/lobbies | Create with `{ "name": "Dylan", "count": 3 }` (3 or 4 seats) |
| POST /api/lobbies/:code/join | Join with `{ "name": "Friend" }` |
| GET /api/rooms/:code | Authenticated private snapshot |
| POST /api/rooms/:code/commands | Submit command and return private snapshot |
| WS /ws?room=:code | Private snapshots, commands, acknowledgements, errors |

Create/join sets the room-specific `hf_CODE` cookie. Never copy that cookie into an invitation. The six-character code is shareable; the cookie authenticates one seat. WebSockets use the browser's same-origin cookie automatically.

Commands have `version:1`, `room`, UUID `id`, expected room `sequence`, and `operation`. Socket-only `sync` requests return the latest private snapshot. Other operations are `ready` (ready boolean), `color` (color index), `settings` (mode), `bot` (seat and optional difficulty), `start`, `leave`, `replace` (seat/difficulty), `abandon`, and `action` (action DTO). Host-only operations and every gameplay action are independently authorized on the server.

Example:

```json
{"version":1,"room":"ABC234","id":"3c15da41-4039-4f74-81c0-59bda33a00db","sequence":8,"operation":"action","action":{"type":"roll"}}
```

The Swift ActionDTO in Sources/HexfrontierMultiplayer/Protocol.swift is the canonical action mapping. Its typed fields include index, resource, otherResource, card, accept, give, take, and tradeID. Resource bundles are exactly five integers in wood/brick/wool/wheat/ore order. Trading responses must carry the current integer trade ID. The browser receives legal actions from the engine instead of implementing game rules.

Snapshots include `version`, `type:"snapshot"`, room, matchID, sequence, eventSequence, viewer, host, seats, mode, and optional game. Game snapshots contain public board, pieces, scores, resource/card counts, history, and only the viewing player's actual hand/cards/legal actions. No RNG state, seed, development deck, credential hashes, or opponents' hands are serialized. The database document is never a response DTO.

Successful socket commands receive `type:"ack"` with their UUID. Errors use `type:"error"`, code and message. A command receipt is committed with its resulting state before publication. Retrying the same UUID from the same seat acknowledges the committed result without a second mutation. A fresh UUID with an old sequence is rejected; sync before choosing a new action. Do not change the UUID merely because an acknowledgement was lost.

The client allows one pending command and reconnects with bounded exponential backoff. Room history is bounded; snapshots repair state rather than promising an unbounded event replay. A disconnected human retains their turn until reconnect or explicit host replacement. Replacement revokes that human's session. The server runs one primary process; horizontal multi-writer hosting is not supported.

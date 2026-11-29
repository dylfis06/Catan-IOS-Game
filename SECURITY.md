# Multiplayer security and operations

The server owns rules, dice, RNG, deck, AI decisions, turn order and victory. All commands go through the Swift engine. PostgreSQL stores the private game document plus idempotency receipts using an expected-sequence conditional update. Actor serialization and a persistence-in-progress guard prevent concurrent local commits. Failed persistence does not publish a candidate state.

Seat tokens contain 256 random bits; only SHA-256 hashes are stored in the room document. Cookies are HttpOnly, SameSite=Strict, and Secure for HTTPS. They expire after 30 days. Public room codes do not authenticate players. There is no account, password recovery, or credential export. Treat database backups as sensitive: they contain private game state and credential hashes.

Production requires HTTPS and an exact PUBLIC_ORIGIN. Do not enable ALLOW_INSECURE_LAN in production. Expose only nginx through your reverse proxy/tunnel. PostgreSQL has no published port; the server binds its published port to localhost. Rate limits cover room creation, joins, reads, upgrades, commands and sync. Proxy-facing backend IP limits are aggregate by proxy address; nginx adds its own address limits. Untrusted forwarded headers are not used to bypass those limits. WebSocket frame/body limits and connection caps bound individual clients. These controls are not a substitute for network-level abuse protection.

Snapshots are explicitly filtered per seat. Logs must never contain cookies, database URLs, tunnel tokens or full private snapshots. Production database errors should remain server-side. Test traces can contain disposable test data; do not upload traces from private real matches publicly.

Keep Deploy/.env untracked. Use a random hexadecimal database password (URL-safe); do not reuse CI's disposable credentials. Restrict backup permissions and test restores. Do not run multiple server replicas against the same rooms. Expired database rooms are cleaned at startup; schedule maintenance/restarts according to your retention policy until periodic cleanup is implemented.

Review dependency updates and run `npm audit` and the full tests before release. Report suspected vulnerabilities privately to the repository owner without publishing session cookies or exploit traces containing private games. Local Linux, database, browser, and restart checks passed as recorded in TESTING.md. Public deployment still requires device and deployment-host validation; no penetration test is claimed.

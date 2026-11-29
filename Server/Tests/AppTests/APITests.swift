import XCTVapor
@testable import App
import HexfrontierMultiplayer
import HexfrontierCore

final class APITests: XCTestCase {
    /// Seed only through the test's database connection; production exposes no fixture endpoint.
    func testPersistedPendingDecisionsThroughHTTP() async throws {
        guard Environment.get("DATABASE_URL") != nil else { throw XCTSkip("PostgreSQL DATABASE_URL required") }
        let app = try await Application.make(.testing)
        try await configure(app)
        do {
            let client = try app.testable(method: .running(hostname: "127.0.0.1", port: 0))
            for pendingTrade in [true, false] {
                let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
                let code = String((0..<6).map { _ in alphabet.randomElement()! })
                let tokens = (0..<3).map { _ in credential() }
                var doc = try RoomDocument(code: code, name: "Host", hash: fingerprint(tokens[0]), count: 3)
                for p in 1...2 {
                    doc.seats[p].name = "Friend \(p)"
                    doc.seats[p].credentialHash = fingerprint(tokens[p])
                    doc.seats[p].expires = Date().addingTimeInterval(86400)
                }
                var state = try GameState(players: [Player(name: "Host"), Player(name: "Friend 1"), Player(name: "Friend 2")], seed: 42)
                state.active = 0; state.turn = 1
                if pendingTrade {
                    state.phase = .actions
                    state.players[0].resources = .one(.lumber, 2)
                    state.players[1].resources = .one(.ore)
                    var engine = GameEngine(state: state)
                    try engine.apply(.offer(to: 1, give: .one(.lumber, 2), take: .one(.ore)), by: 0)
                    state = engine.state
                } else {
                    state.phase = .discard
                    state.players[1].resources = .one(.lumber, 8)
                    state.discards = [1: 4]
                }
                doc.game = SaveData(state: state)
                let repository = Repository(db: app.db)
                try await repository.create(doc)
                let cookie = "\(cookieName(code))=\(tokens[1])"
                var before: Snapshot?
                try await client.test(.GET, "api/rooms/\(code)", headers: ["Cookie": cookie], afterResponse: { res async throws in
                    XCTAssertEqual(res.status, .ok)
                    before = try res.content.decode(Snapshot.self)
                })
                let view = try XCTUnwrap(before)
                XCTAssertEqual(view.game?.decisionPlayer, 1)
                XCTAssertEqual(view.game?.phase, pendingTrade ? .trade : .discard)
                let action = pendingTrade
                    ? ActionDTO(type: "respond", accept: true, tradeID: view.game?.trade?.id)
                    : ActionDTO(type: "discard", give: [4,0,0,0,0])
                let message = ClientMessage(room: code, sequence: view.sequence, operation: "action", action: action)
                for _ in 0..<2 {
                    try await client.test(.POST, "api/rooms/\(code)/commands", beforeRequest: { req in
                        req.headers.add(name: .cookie, value: cookie)
                        req.headers.add(name: .origin, value: Environment.get("PUBLIC_ORIGIN")!)
                        try req.content.encode(message)
                    }, afterResponse: { res async throws in
                        XCTAssertEqual(res.status, .ok, res.body.string)
                        let after = try res.content.decode(Snapshot.self)
                        XCTAssertEqual(after.sequence, view.sequence + 1)
                        XCTAssertEqual(after.game?.hand, pendingTrade ? [2,0,0,0,0] : [4,0,0,0,0])
                        XCTAssertEqual(after.game?.phase, pendingTrade ? .actions : .robber)
                    })
                }
                let committed = try await repository.load(code)
                XCTAssertEqual(committed.sequence, view.sequence + 1)
                XCTAssertNotNil(committed.receipts[message.id])
            }
            try await app.asyncShutdown()
        } catch { try? await app.asyncShutdown(); throw error }
    }
    func testRealDatabaseCreateAndPrivateSnapshot() async throws {
        guard Environment.get("DATABASE_URL") != nil else { throw XCTSkip("PostgreSQL DATABASE_URL required") }
        let app = try await Application.make(.testing)
        try await configure(app)
        do {
            let client = try app.testable(method: .running(hostname: "127.0.0.1", port: 0))
            var cookie = "", code = ""
            try await client.test(.POST, "api/lobbies", beforeRequest: { req in
                req.headers.add(name: .origin, value: Environment.get("PUBLIC_ORIGIN")!)
                try req.content.encode(CreateInput(name: "Test host", count: 3))
            }, afterResponse: { res async throws in
                XCTAssertEqual(res.status, .ok)
                let snapshot = try res.content.decode(Snapshot.self)
                code = snapshot.room
                cookie = res.headers[.setCookie].first!.components(separatedBy: ";")[0]
                XCTAssertEqual(snapshot.viewer, 0); XCTAssertNil(snapshot.game)
                XCTAssertFalse(res.body.string.contains("credentialHash"))
            })
            try await client.test(.GET, "api/rooms/\(code)", afterResponse: { res async throws in XCTAssertEqual(res.status, .unauthorized) })
            try await client.test(.GET, "api/rooms/\(code)", beforeRequest: { $0.headers.add(name: .cookie, value: cookie) }, afterResponse: { res async throws in XCTAssertEqual(res.status, .ok) })
            try await client.test(.POST, "api/lobbies", beforeRequest: { req in
                req.headers.add(name: .origin, value: "https://untrusted.invalid")
                try req.content.encode(CreateInput(name: "Other", count: 3))
            }, afterResponse: { res async throws in XCTAssertEqual(res.status, .forbidden) })
            try await app.asyncShutdown()
        } catch { try? await app.asyncShutdown(); throw error }
    }
}

import XCTest
@testable import HexfrontierMultiplayer
import HexfrontierCore

actor MemoryStore {
    var value: RoomDocument?
    var fail = false
    func save(_ value: RoomDocument, previous: Int) throws {
        if fail { throw NetworkError("storage", "Unavailable") }
        if let old = self.value { XCTAssertEqual(old.sequence, previous) }
        self.value = value
    }
    func read() -> RoomDocument? { value }
    func failing() { fail = true }
}
final class SessionTests: XCTestCase {
    func configured(state: GameState) throws -> (RoomDocument, RoomSession, MemoryStore) {
        var document = try RoomDocument(code: "ABC234", name: "Host", hash: "host", count: 3)
        for p in 1...2 { document.seats[p].name = "Friend \(p)"; document.seats[p].credentialHash = "human\(p)"; document.seats[p].expires = Date().addingTimeInterval(86400) }
        document.game = SaveData(state: state)
        let db = MemoryStore()
        return (document, try RoomSession(document) { try await db.save($0, previous: $1) }, db)
    }
    func testPendingTradeReconnectAndSingleExchange() async throws {
        var state = try GameState(players: [Player(name: "Host"), Player(name: "Friend 1"), Player(name: "Friend 2")], seed: 42)
        state.phase = .actions; state.active = 0; state.turn = 1
        state.players[0].resources = .one(.lumber, 2); state.players[1].resources = .one(.ore)
        let (_, room, db) = try configured(state: state)
        let proposal = ClientMessage(room: "ABC234", sequence: 0, operation: "action", action: ActionDTO(type: "offer", index: 1, give: [2,0,0,0,0], take: [0,0,0,0,1]))
        _ = try await room.command(proposal, hash: "host")
        let persisted = await db.read(), saved = try XCTUnwrap(persisted)
        let restored = try RoomSession(saved) { try await db.save($0, previous: $1) }
        let pending = try await restored.snapshot(hash: "human1")
        XCTAssertEqual(pending.game?.phase, .trade); XCTAssertEqual(pending.game?.decisionPlayer, 1)
        let accept = ClientMessage(room: "ABC234", sequence: pending.sequence, operation: "action", action: ActionDTO(type: "respond", accept: true, tradeID: pending.game?.trade?.id))
        _ = try await restored.command(accept, hash: "human1")
        _ = try await restored.command(accept, hash: "human1")
        let after = try await restored.snapshot(hash: "host")
        XCTAssertEqual(after.game?.hand, [0,0,0,0,1]); XCTAssertEqual(after.game?.phase, .actions)
        let rival = try await restored.snapshot(hash: "human1")
        XCTAssertEqual(rival.game?.hand, [2,0,0,0,0])
    }
    func testDiscardRecoveryAndRobberDecision() async throws {
        var state = try GameState(players: [Player(name: "Host"), Player(name: "Friend 1"), Player(name: "Friend 2")], seed: 42)
        state.phase = .discard; state.active = 0; state.turn = 1
        state.players[0].resources = .one(.lumber, 8); state.players[1].resources = .one(.ore, 8); state.discards = [0:4,1:4]
        let (_, room, db) = try configured(state: state)
        _ = try await room.command(ClientMessage(room: "ABC234", sequence: 0, operation: "action", action: ActionDTO(type: "discard", give: [4,0,0,0,0])), hash: "host")
        let persisted = await db.read(), saved = try XCTUnwrap(persisted)
        let restored = try RoomSession(saved) { try await db.save($0, previous: $1) }
        let pending = try await restored.snapshot(hash: "human1")
        XCTAssertEqual(pending.game?.discardCount, 4)
        _ = try await restored.command(ClientMessage(room: "ABC234", sequence: pending.sequence, operation: "action", action: ActionDTO(type: "discard", give: [0,0,0,0,4])), hash: "human1")
        let robber = try await restored.snapshot(hash: "host")
        XCTAssertEqual(robber.game?.phase, .robber)
        let move = try XCTUnwrap(robber.game?.legal.first { $0.type == "moveRobber" })
        _ = try await restored.command(ClientMessage(room: "ABC234", sequence: robber.sequence, operation: "action", action: move), hash: "host")
        let result = try await restored.snapshot(hash: "host")
        XCTAssertNotEqual(result.game?.robber, state.robber)
    }
    func testConflictingConcurrentCommandsCommitOnce() async throws {
        let (room, _) = try await make(3)
        let view = try await room.snapshot(hash: "host"), p = view.game!.decisionPlayer
        let hash = p == 0 ? "host" : "human\(p)", own = try await room.snapshot(hash: p == 0 ? "host" : "human\(p)")
        let action = own.game!.legal[0]
        let count = await withTaskGroup(of: Int.self, returning: Int.self) { group in
            for _ in 0..<2 { group.addTask {
                do { _ = try await room.command(ClientMessage(room: own.room, sequence: own.sequence, operation: "action", action: action), hash: hash); return 1 } catch { return 0 }
            } }
            var successes = 0; for await result in group { successes += result }; return successes
        }
        XCTAssertEqual(count, 1)
        let after = try await room.snapshot(hash: hash)
        XCTAssertEqual(after.sequence, own.sequence + 1)
    }
    func make(_ humans: Int, count: Int = 3) async throws -> (RoomSession, MemoryStore) {
        let doc = try RoomDocument(code: "ABC234", name: "Host", hash: "host", count: count)
        let db = MemoryStore()
        let room = try RoomSession(doc) { try await db.save($0, previous: $1) }
        for n in 1..<humans { _ = try await room.join(name: "Friend \(n)", hash: "human\(n)") }
        for n in humans..<count {
            var cmd = ClientMessage(room: doc.code, sequence: try await room.snapshot(hash: "host").sequence, operation: "bot")
            cmd.seat = n; cmd.difficulty = .hard; _ = try await room.command(cmd, hash: "host")
        }
        for n in 0..<humans {
            let hash = n == 0 ? "host" : "human\(n)"
            var cmd = ClientMessage(room: doc.code, sequence: try await room.snapshot(hash: hash).sequence, operation: "ready")
            cmd.ready = true; _ = try await room.command(cmd, hash: hash)
        }
        _ = try await room.command(ClientMessage(room: doc.code, sequence: try await room.snapshot(hash: "host").sequence, operation: "start"), hash: "host")
        return (room, db)
    }
    func testBotNamesAreUniqueAndAvoidHumanNames() async throws {
        // The host takes a name from the bot pool; three bots must still all differ from it and each other.
        let doc = try RoomDocument(code: "ABC234", name: "Hollis", hash: "host", count: 4)
        let room = try RoomSession(doc) { _, _ in }
        for seat in 1...3 {
            var cmd = ClientMessage(room: doc.code, sequence: try await room.snapshot(hash: "host").sequence, operation: "bot")
            cmd.seat = seat; cmd.difficulty = .medium; _ = try await room.command(cmd, hash: "host")
        }
        let names = try await room.snapshot(hash: "host").seats.map(\.name)
        XCTAssertEqual(Set(names.map { $0.lowercased() }).count, 4, "\(names)")
        for name in names.dropFirst() { XCTAssertTrue(RoomDocument.botNames.contains(name), name) }
        // Changing a bot's difficulty keeps its name.
        var change = ClientMessage(room: doc.code, sequence: try await room.snapshot(hash: "host").sequence, operation: "bot")
        change.seat = 2; change.difficulty = .hard; _ = try await room.command(change, hash: "host")
        let renamed = try await room.snapshot(hash: "host").seats[2].name
        XCTAssertEqual(renamed, names[2])
        // A bot whose name collides with a human is renamed; the human keeps theirs.
        var document = doc
        document.seats[1].difficulty = .easy; document.seats[1].name = "Xanthe"
        document.seats[2].name = "xanthe"; document.seats[2].credentialHash = "human"
        document.assignBotNames()
        XCTAssertEqual(document.seats[2].name, "xanthe")
        XCTAssertNotEqual(document.seats[1].name.lowercased(), "xanthe")
        XCTAssertNotEqual(document.seats[1].name.lowercased(), "hollis")
    }
    func testSeatAndInputSecurity() async throws {
        XCTAssertThrowsError(try RoomDocument(code: "ABC234", name: "Host", hash: "x", count: 2))
        XCTAssertThrowsError(try RoomDocument.displayName("<script>"))
        XCTAssertThrowsError(try ActionDTO(type: "discard", give: [1]).action())
        XCTAssertThrowsError(try ActionDTO(type: "offer", index: 1, give: [-1,0,0,0,0], take: [0,1,0,0,0]).action())
        let (room, _) = try await make(3)
        do { _ = try await room.snapshot(hash: "forged"); XCTFail() } catch {}
        do { _ = try await room.join(name: "Extra", hash: "extra"); XCTFail() } catch {}
        let view = try await room.snapshot(hash: "host")
        do { _ = try await room.command(ClientMessage(room: view.room, sequence: view.sequence, operation: "abandon"), hash: "human1"); XCTFail() } catch {}
    }
    func testPrivateViewAndRestartAndDuplicateDelivery() async throws {
        let (room, db) = try await make(3)
        let first = try await room.snapshot(hash: "host")
        let p = try XCTUnwrap(first.game?.decisionPlayer), hash = p == 0 ? "host" : "human\(p)"
        let view = try await room.snapshot(hash: hash)
        let command = ClientMessage(room: view.room, sequence: view.sequence, operation: "action", action: try XCTUnwrap(view.game?.legal.first))
        _ = try await room.command(command, hash: hash)
        let persisted = await db.read()
        let saved = try XCTUnwrap(persisted)
        let restored = try RoomSession(JSONDecoder().decode(RoomDocument.self, from: JSONEncoder().encode(saved))) { _,_ in }
        let retry = try await restored.command(command, hash: hash)
        XCTAssertEqual(retry?.sequence, saved.sequence)
        let encoded = try JSONEncoder().encode(try await restored.snapshot(hash: hash))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        let game = try XCTUnwrap(json["game"] as? [String: Any])
        XCTAssertNil(game["random"]); XCTAssertNil(game["deck"]); XCTAssertNil(game["seed"])
        for player in try XCTUnwrap(game["players"] as? [[String: Any]]) { XCTAssertNil(player["resources"]); XCTAssertNil(player["cards"]) }
        for seat in try XCTUnwrap(json["seats"] as? [[String: Any]]) { XCTAssertNil(seat["credentialHash"]); XCTAssertNil(seat["expires"]) }
        do { _ = try await restored.command(command, hash: p == 0 ? "human1" : "host"); XCTFail() } catch {}
    }
    func testCompleteMatchesWithIndependentHumanSeats() async throws {
        for (humans, count) in [(2,3),(3,3),(4,4),(1,4)] {
            let (room, db) = try await make(humans, count: count)
            var steps = 0
            while steps < 8000 {
                let snapshot = try await room.snapshot(hash: "host")
                if snapshot.game?.winner != nil { break }
                if try await room.stepBot() { steps += 1; continue }
                let persisted = await db.read()
        let saved = try XCTUnwrap(persisted)
                let state = try XCTUnwrap(saved.game?.state), p = state.decisionPlayer
                let action = AIPlayer.choose(AIObservation(state: state, player: p), difficulty: .hard)
                var dto = ActionDTO(action); dto.tradeID = state.broadcastTrade?.id ?? state.trade?.id
                let cmd = ClientMessage(room: saved.code, sequence: saved.sequence, operation: "action", action: dto)
                _ = try await room.command(cmd, hash: p == 0 ? "host" : "human\(p)")
                steps += 1
            }
            XCTAssertLessThan(steps, 8000)
            let result = try await room.snapshot(hash: "host")
            XCTAssertNotNil(result.game?.winner)
        }
    }
    func testPersistenceFailureDoesNotCommitAndStaleCommandsFail() async throws {
        let (room, db) = try await make(3)
        let before = try await room.snapshot(hash: "host"), p = before.game!.decisionPlayer
        let hash = p == 0 ? "host" : "human\(p)", view = try await room.snapshot(hash: p == 0 ? "host" : "human\(p)")
        var cmd = ClientMessage(room: view.room, sequence: view.sequence - 1, operation: "action", action: view.game!.legal.first)
        do { _ = try await room.command(cmd, hash: hash); XCTFail() } catch {}
        cmd.sequence = view.sequence
        await db.failing()
        do { _ = try await room.command(cmd, hash: hash); XCTFail() } catch {}
        let after = try await room.snapshot(hash: hash)
        XCTAssertEqual(after.sequence, before.sequence)
    }
}

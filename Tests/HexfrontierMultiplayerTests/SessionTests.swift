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

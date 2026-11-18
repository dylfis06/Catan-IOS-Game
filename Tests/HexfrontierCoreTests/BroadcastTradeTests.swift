import XCTest
@testable import HexfrontierCore

final class BroadcastTradeTests: XCTestCase {
    private func prepared(_ count: Int = 4) throws -> GameEngine {
        var state = try fixture(count)
        state.active = 0; state.turn = 1; state.phase = .actions
        grant(.one(.lumber, 2), 0, &state)
        for p in 1..<count { grant(.one(.brick, 2), p, &state) }
        var engine = GameEngine(state: state)
        try engine.apply(.offerAll(give: .one(.lumber), take: .one(.brick)), by: 0)
        return engine
    }
    func testAllCollectsMultipleAcceptancesAndExecutesOnlyChosenTrade() throws {
        var engine = try prepared()
        let hands = engine.state.players.map(\.resources)
        XCTAssertEqual(engine.state.broadcastTrade?.recipients, [1, 2, 3])
        for p in 1...3 { try engine.apply(.respond(accept: true), by: p) }
        XCTAssertEqual(engine.state.players.map(\.resources), hands)
        XCTAssertEqual(engine.state.decisionPlayer, 0)
        XCTAssertEqual(engine.state.offersThisTurn, 1)
        for difficulty in Difficulty.allCases {
            XCTAssertEqual(AIPlayer.choose(AIObservation(state: engine.state, player: 0), difficulty: difficulty), .chooseTrade(player: 1))
        }
        try engine.apply(.chooseTrade(player: 2), by: 0)
        XCTAssertEqual(engine.state.players[0].resources, Resources(1, 1))
        XCTAssertEqual(engine.state.players[2].resources, Resources(1, 1))
        XCTAssertEqual(engine.state.players[1].resources, hands[1])
        XCTAssertEqual(engine.state.players[3].resources, hands[3])
        XCTAssertNil(engine.state.broadcastTrade)
        XCTAssertNil(engine.state.trade)
        let committed = engine.state
        for action in [GameAction.chooseTrade(player: 1), .chooseTrade(player: 2), .respond(accept: true), .cancelTrade] {
            XCTAssertThrowsError(try engine.apply(action, by: 0))
            XCTAssertEqual(engine.state, committed)
        }
    }
    func testCounterofferDoesNotChangeOriginalProposalForOtherRivals() throws {
        var engine = try prepared(3)
        try engine.apply(.counter(give: .one(.brick, 2), take: .one(.lumber)), by: 1)
        XCTAssertEqual(engine.state.trade?.responder, 2)
        XCTAssertEqual(engine.state.trade?.take, .one(.brick))
        try engine.apply(.respond(accept: true), by: 2)
        XCTAssertEqual(engine.state.broadcastTrade?.responses.map(\.reply), [.countered, .accepted])
        try engine.apply(.chooseTrade(player: 1), by: 0)
        XCTAssertEqual(engine.state.players[0].resources, Resources(1, 2))
        XCTAssertEqual(engine.state.players[2].resources, .one(.brick, 2))
    }
    func testInsufficientResponseAndCounterAreAtomic() throws {
        var engine = try prepared(3)
        var state = engine.state
        state.bank = state.bank + state.players[1].resources
        state.players[1].resources = Resources()
        engine = GameEngine(state: state)
        XCTAssertFalse(state.legalActions(for: 1).contains(.respond(accept: true)))
        XCTAssertThrowsError(try engine.apply(.respond(accept: true), by: 1))
        XCTAssertThrowsError(try engine.apply(.counter(give: .one(.brick), take: .one(.lumber)), by: 1))
        XCTAssertEqual(engine.state, state)
        for difficulty in Difficulty.allCases {
            XCTAssertEqual(AIPlayer.choose(AIObservation(state: state, player: 1), difficulty: difficulty), .respond(accept: false))
        }
        try engine.apply(.respond(accept: false), by: 1)
        XCTAssertEqual(engine.state.decisionPlayer, 2)
    }
    func testFinalChoiceRevalidatesBothHands() throws {
        for depleted in [0, 1] {
            var engine = try prepared(3)
            try engine.apply(.respond(accept: true), by: 1)
            try engine.apply(.respond(accept: false), by: 2)
            var state = engine.state
            state.bank = state.bank + state.players[depleted].resources
            state.players[depleted].resources = Resources()
            engine = GameEngine(state: state)
            XCTAssertFalse(state.legalActions(for: 0).contains(.chooseTrade(player: 1)))
            XCTAssertThrowsError(try engine.apply(.chooseTrade(player: 1), by: 0))
            XCTAssertEqual(engine.state, state)
            try engine.apply(.cancelTrade, by: 0)
        }
    }
    func testUnaffordableCounterCanBeViewedButNotChosen() throws {
        var engine = try prepared(3)
        try engine.apply(.counter(give: .one(.brick), take: .one(.lumber, 3)), by: 1)
        try engine.apply(.respond(accept: false), by: 2)
        XCTAssertThrowsError(try engine.apply(.chooseTrade(player: 1), by: 0))
        XCTAssertEqual(Resources.one(.lumber, 3).missing(from: engine.state.players[0].resources), .one(.lumber))
        try engine.apply(.cancelTrade, by: 0)
    }
    func testUnauthorizedEarlyDuplicateAndDeclinedChoicesFail() throws {
        var engine = try prepared(3)
        XCTAssertThrowsError(try engine.apply(.chooseTrade(player: 1), by: 0))
        XCTAssertThrowsError(try engine.apply(.respond(accept: true), by: 0))
        try engine.apply(.respond(accept: false), by: 1)
        let pending = engine.state
        XCTAssertThrowsError(try engine.apply(.respond(accept: true), by: 1))
        XCTAssertEqual(engine.state, pending)
        try engine.apply(.respond(accept: false), by: 2)
        XCTAssertEqual(engine.state.legalActions(for: 0), [.cancelTrade])
        XCTAssertThrowsError(try engine.apply(.chooseTrade(player: 1), by: 0))
        try engine.apply(.cancelTrade, by: 0)
        XCTAssertEqual(engine.state.phase, .actions)
    }
    func testSaveResumeDuringCollectionAndSelection() throws {
        var engine = try prepared(3)
        try engine.apply(.counter(give: .one(.brick, 2), take: .one(.lumber)), by: 1)
        for stage in 0...1 {
            let restored = try SaveData.decode(SaveData(state: engine.state).encoded()).state
            XCTAssertEqual(restored, engine.state)
            var resumed = GameEngine(state: restored)
            let action: GameAction = stage == 0 ? .respond(accept: true) : .chooseTrade(player: 1)
            let p = engine.state.decisionPlayer
            try engine.apply(action, by: p); try resumed.apply(action, by: p)
            XCTAssertEqual(resumed.state, engine.state)
        }
    }
    func testLegacySaveWithoutBroadcastFieldStillLoads() throws {
        var state = try actionFixture()
        grant(.one(.lumber), 0, &state)
        grant(.one(.brick), 1, &state)
        var engine = GameEngine(state: state)
        try engine.apply(.offer(to: 1, give: .one(.lumber), take: .one(.brick)), by: 0)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: SaveData(state: engine.state).encoded()) as? [String: Any])
        var saved = try XCTUnwrap(json["state"] as? [String: Any])
        saved.removeValue(forKey: "broadcastTrade"); json["state"] = saved
        var restored = GameEngine(state: try SaveData.decode(JSONSerialization.data(withJSONObject: json)).state)
        try restored.apply(.respond(accept: true), by: 1)
        XCTAssertEqual(restored.state.players[0].resources, .one(.brick))
    }
    func testInvalidSavedBroadcastIsRejected() throws {
        var state = try prepared(3).state
        state.broadcastTrade?.recipients = [0, 1]
        XCTAssertThrowsError(try SaveData(state: state).encoded())
    }
    func testUnfundedInitialBroadcastAndOfferLimitCannotBeBypassed() throws {
        var state = try actionFixture()
        var engine = GameEngine(state: state)
        XCTAssertThrowsError(try engine.apply(.offerAll(give: .one(.lumber), take: .one(.brick)), by: 0))
        XCTAssertEqual(engine.state, state)
        grant(.one(.lumber), 0, &state)
        state.offersThisTurn = 8
        engine = GameEngine(state: state)
        XCTAssertThrowsError(try engine.apply(.offerAll(give: .one(.lumber), take: .one(.brick)), by: 0))
        XCTAssertEqual(engine.state, state)
    }
}

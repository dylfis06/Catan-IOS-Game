import XCTest
@testable import HexfrontierCore

final class OverhaulTests: XCTestCase {
    func testUnlimitedBankTradeBeyondPhysicalSupplyAndNoFreePersonalCards() throws {
        var state = try actionFixture()
        grant(.one(.ore, 120), 0, &state)
        grant(.one(.grain, 100), 1, &state)
        var engine = GameEngine(state: state)
        for _ in 0..<30 { try engine.apply(.bank(give: .ore, take: .grain), by: 0) }
        XCTAssertEqual(engine.state.players[0].resources, .one(.grain, 30))
        XCTAssertEqual(engine.state.bank, .unlimited)
        let before = engine.state
        XCTAssertThrowsError(try engine.apply(.bank(give: .ore, take: .grain), by: 0))
        XCTAssertEqual(engine.state, before)
    }
    func testNegativeInventoriesAndOverflowAreRejectedAtomically() throws {
        var state = try actionFixture()
        state.players[0].resources = .one(.ore, -1)
        XCTAssertThrowsError(try state.validate())
        state.players[0].resources = .one(.ore, Int.max - 2)
        state.players[1].resources = .one(.ore, 10)
        state.phase = .monopoly
        var engine = GameEngine(state: state)
        XCTAssertThrowsError(try engine.apply(.monopoly(.ore), by: 0))
        XCTAssertEqual(engine.state, state)
    }
    func testLegacyFiniteBankAndResourceNamesMigrate() throws {
        var state = try actionFixture()
        grant(.one(.lumber, 3), 0, &state)
        state.history = [GameEvent(.production, 0, "Produced 3 Lumber, 1 Grain")]
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: SaveData(state: state).encoded()) as? [String: Any])
        object["version"] = 1
        var saved = try XCTUnwrap(object["state"] as? [String: Any])
        saved["bank"] = ["values": [16, 19, 19, 19, 19]]
        object["state"] = saved
        let migrated = try SaveData.decode(JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(migrated.version, 2)
        XCTAssertEqual(migrated.state.players[0].resources, .one(.lumber, 3))
        XCTAssertEqual(migrated.state.history[0].message, "Produced 3 Wood, 1 Wheat")
        XCTAssertEqual(Resource.allCases.map(\.name), ["Wood", "Brick", "Wool", "Wheat", "Ore"])
    }
    func testIdempotentProposalAndAcceptanceDelivery() throws {
        var state = try actionFixture()
        grant(.one(.lumber, 2), 0, &state); grant(.one(.brick, 2), 1, &state)
        var engine = GameEngine(state: state)
        let offer = GameAction.offerAll(give: .one(.lumber), take: .one(.brick))
        let events = try engine.apply(offer, by: 0, commandID: "offer", expectedRevision: 0)
        let proposed = engine.state
        XCTAssertThrowsError(try engine.apply(.respond(accept: true), by: 1, expectedTradeID: -99))
        XCTAssertEqual(engine.state, proposed)
        XCTAssertEqual(try engine.apply(offer, by: 0, commandID: "offer", expectedRevision: 0), [])
        XCTAssertEqual(engine.state, proposed)
        XCTAssertNotNil(engine.state.broadcastTrade?.id)
        XCTAssertNotNil(events.first?.id)
        try engine.apply(.respond(accept: true), by: 1)
        try engine.apply(.respond(accept: false), by: 2)
        let revision = engine.state.revision
        try engine.apply(.chooseTrade(player: 1), by: 0, commandID: "choose", expectedRevision: revision)
        let completed = engine.state
        XCTAssertEqual(try engine.apply(.chooseTrade(player: 1), by: 0, commandID: "choose", expectedRevision: revision), [])
        XCTAssertEqual(engine.state, completed)
        var restored = GameEngine(state: try SaveData.decode(SaveData(state: completed).encoded()).state)
        XCTAssertEqual(try restored.apply(.chooseTrade(player: 1), by: 0, commandID: "choose", expectedRevision: revision), [])
        XCTAssertEqual(restored.state, completed)
        XCTAssertThrowsError(try engine.apply(offer, by: 0, commandID: "old-offer", expectedRevision: 0))
    }
    private func tradePlan() throws -> GameState {
        var state = try actionFixture()
        // No connected road: the concrete next plan is a development card, one wheat short.
        grant(Resources(1, 0, 1, 0, 1), 0, &state)
        grant(.one(.grain, 2), 1, &state)
        return state
    }
    func testAIUsesConcreteNeedThenDoesNotRepeatRejectedOffer() throws {
        for difficulty in Difficulty.allCases {
            let state = try tradePlan()
            var engine = GameEngine(state: state)
            let offer = AIPlayer.choose(AIObservation(state: state, player: 0), difficulty: difficulty)
            guard case .offer = offer else { return XCTFail("Strategically useful trade should remain available") }
            try engine.apply(offer, by: 0)
            try engine.apply(.respond(accept: false), by: engine.state.decisionPlayer)
            let next = AIPlayer.choose(AIObservation(state: engine.state, player: 0), difficulty: difficulty)
            if case .offer = next { XCTFail("Repeated offer on same turn") }
            var later = engine.state; later.turn += later.players.count; later.offersThisTurn = 0
            XCTAssertNotEqual(AIPlayer.choose(AIObservation(state: later, player: 0), difficulty: difficulty), offer)
            XCTAssertEqual(try SaveData.decode(SaveData(state: later).encoded()).state.tradeAttempts, later.tradeAttempts)
        }
    }
    func testAINeverTradesWithoutNeedOrInsteadOfReadyBuild() throws {
        for difficulty in Difficulty.allCases {
            var state = try tradePlan()
            grant(.one(.grain), 0, &state)
            let action = AIPlayer.choose(AIObservation(state: state, player: 0), difficulty: difficulty)
            XCTAssertEqual(action, .buyCard)
            state = try actionFixture()
            XCTAssertEqual(AIPlayer.choose(AIObservation(state: state, player: 0), difficulty: difficulty), .endTurn)
        }
    }
    func testAIRejectsNearWinnerAndPrefersEfficientPort() throws {
        var state = try tradePlan()
        // Public 8 VP through four cities, respecting the distance rule.
        for _ in 0..<4 {
            let v = state.board.vertices.indices.first { state.canSettle($0, player: 1, initial: true) }!
            state.buildings[v] = Building(owner: 1, city: true)
        }
        for difficulty in Difficulty.allCases {
            if case .offer = AIPlayer.choose(AIObservation(state: state, player: 0), difficulty: difficulty) { XCTFail("Helping a near-winner") }
        }
        state = try tradePlan(); grant(.one(.lumber, 3), 0, &state)
        for difficulty in Difficulty.allCases {
            XCTAssertEqual(AIPlayer.choose(AIObservation(state: state, player: 0), difficulty: difficulty), .bank(give: .lumber, take: .grain))
        }
    }
    func testPerspectiveSignsAndPresentationDeliveryAreAccurate() throws {
        let offer = TradeOffer(proposer: 1, responder: 0, give: .one(.grain, 2), take: .one(.lumber))
        let perspective = TradePerspective(offer: offer, viewer: 0)
        XCTAssertEqual(perspective.give, .one(.lumber)); XCTAssertEqual(perspective.receive, .one(.grain, 2))
        var state = try actionFixture(); grant(.one(.ore, 4), 0, &state)
        var engine = GameEngine(state: state)
        let events = try engine.apply(.bank(give: .ore, take: .grain), by: 0)
        let batch = PresentationBatch(before: state, after: engine.state, events: events, viewer: 0)
        XCTAssertEqual(batch.ownDelta[.ore], -4); XCTAssertEqual(batch.ownDelta[.grain], 1)
        var queue = PresentationQueue(); queue.enqueue(batch); queue.enqueue(batch)
        XCTAssertEqual(queue.next(), batch); XCTAssertNil(queue.next())
        queue.enqueue(batch); XCTAssertNil(queue.next())
    }
    func testHardAIWaitsForReliableNaturalProduction() throws {
        var state = try actionFixture()
        let wheat = try XCTUnwrap(state.board.hexes.first { $0.resource == .grain && $0.pips >= 4 })
        state.buildings[wheat.vertices[0]] = Building(owner: 0, city: true)
        let site = try XCTUnwrap(state.board.vertices.indices.first { state.canSettle($0, player: 0, initial: true) })
        state.buildings[site] = Building(owner: 0)
        grant(Resources(1, 0, 0, 1, 3), 0, &state)
        grant(.one(.grain, 2), 1, &state)
        let observation = AIObservation(state: state, player: 0)
        XCTAssertEqual(AIPlayer.plannedCost(observation, difficulty: .hard), .city)
        XCTAssertGreaterThanOrEqual(AIPlayer.expectedProduction(observation)[Resource.grain.rawValue], 0.2)
        XCTAssertEqual(AIPlayer.choose(observation, difficulty: .hard), .endTurn)
    }
    func testAllPlaybackSpeedsHaveIdenticalSeededOutcomes() throws {
        var reference: GameState?
        for speed in PlaybackSpeed.allCases {
            var engine = GameEngine(state: try fixture(seed: 986))
            var queue = PresentationQueue()
            for _ in 0..<120 {
                let before = engine.state, player = engine.state.decisionPlayer
                let action = AIPlayer.choose(AIObservation(state: before, player: player), difficulty: .medium)
                let events = try engine.apply(action, by: player)
                queue.enqueue(PresentationBatch(before: before, after: engine.state, events: events, viewer: 0))
                while let batch = queue.next() { for event in batch.events { XCTAssertGreaterThanOrEqual(speed.duration(for: event.kind), 0) } }
            }
            if let reference { XCTAssertEqual(engine.state, reference) } else { reference = engine.state }
        }
        XCTAssertEqual(PlaybackSpeed.fast.actionPause, 0.45)
        XCTAssertGreaterThan(PlaybackSpeed.normal.actionPause, PlaybackSpeed.fast.actionPause)
        XCTAssertEqual(PlaybackSpeed.instant.actionPause, 0)
    }
    func testPublicEventsNeverRevealStolenIdentity() throws {
        var state = try actionFixture(); state.phase = .robber
        let hex = (state.robber + 1) % 19
        state.buildings[state.board.hexes[hex].vertices[0]] = Building(owner: 1)
        grant(.one(.ore), 1, &state)
        var engine = GameEngine(state: state)
        try engine.apply(.moveRobber(hex), by: 0)
        let events = try engine.apply(.steal(1), by: 0)
        XCTAssertTrue(events.allSatisfy { $0.resources == nil && !$0.message.contains("Ore") })
    }
}

import XCTest
@testable import HexfrontierCore

func fixture(_ count: Int = 3, seed: UInt64 = 42) throws -> GameState {
    try GameState(players: (0..<count).map { Player(name: "Player \($0)", difficulty: .medium) }, seed: seed)
}
func grant(_ cards: Resources, _ player: Int, _ state: inout GameState) {
    state.bank = state.bank - cards; state.players[player].resources = state.players[player].resources + cards
}
func giveCard(_ kind: DevelopmentCard, _ state: inout GameState, bought: Int = 0) {
    state.deck.remove(at: state.deck.firstIndex(of: kind)!); state.players[state.active].cards.append(HeldCard(kind, turn: bought))
}
func actionFixture() throws -> GameState { var s = try fixture(); s.active = 0; s.turn = 1; s.phase = .actions; return s }

final class EngineTests: XCTestCase {
    func testAIProductionAndDecisionsIgnoreDictionaryInsertionOrder() throws {
        var a = try actionFixture()
        for i in 0..<7 {
            let v = a.board.vertices.indices.first { a.canSettle($0, player: 0, initial: true) }!
            a.buildings[v] = Building(owner: 0, city: i < 4)
        }
        grant(Resources(3,3,3,3,3), 0, &a)
        let reference = AIObservation(state: a, player: 0)
        for _ in 0..<30 {
            var b = a
            b.buildings = Dictionary(uniqueKeysWithValues: a.buildings.keys.sorted().reversed().map { ($0, a.buildings[$0]!) })
            let observation = AIObservation(state: b, player: 0)
            XCTAssertEqual(AIPlayer.expectedProduction(reference), AIPlayer.expectedProduction(observation))
            for difficulty in Difficulty.allCases {
                XCTAssertEqual(AIPlayer.choose(reference, difficulty: difficulty), AIPlayer.choose(observation, difficulty: difficulty))
            }
        }
    }
    func testPurchasedVictoryCardWinsImmediately() throws {
        var s = try actionFixture()
        for i in 0..<5 {
            let v = s.board.vertices.indices.first { s.canSettle($0, player: 0, initial: true) }!
            s.buildings[v] = Building(owner: 0, city: i < 4)
        }
        XCTAssertEqual(s.score(0), 9)
        s.deck.remove(at: s.deck.firstIndex(of: .victoryPoint)!); s.deck.append(.victoryPoint)
        grant(.development, 0, &s)
        var e = GameEngine(state: s); try e.apply(.buyCard, by: 0)
        XCTAssertEqual(e.state.winner, 0); XCTAssertEqual(e.state.score(0), 9); XCTAssertEqual(e.state.score(0, hidden: true), 10)
    }
    func testSavePreservesFutureRandomSequence() throws {
        var original = GameEngine(state: try fixture())
        for _ in 0..<30 {
            let p = original.state.decisionPlayer
            try original.apply(AIPlayer.choose(AIObservation(state: original.state, player: p), difficulty: .medium), by: p)
        }
        var restored = GameEngine(state: try SaveData.decode(SaveData(state: original.state).encoded()).state)
        for _ in 0..<40 {
            let p = original.state.decisionPlayer
            let action = AIPlayer.choose(AIObservation(state: original.state, player: p), difficulty: .medium)
            try original.apply(action, by: p); try restored.apply(action, by: p)
            XCTAssertEqual(original.state, restored.state)
        }
    }
    func testSetupSnakeAndStartingResources() throws {
        for count in [3, 4] {
            var engine = GameEngine(state: try fixture(count))
            let order = engine.state.setupOrder
            XCTAssertEqual(Array(order.prefix(count)), Array(order.suffix(count).reversed()))
            for player in order {
                XCTAssertEqual(engine.state.active, player)
                let action = engine.state.legalActions(for: player).first!
                let before = engine.state.players[player].resources.total
                try engine.apply(action, by: player)
                let second = engine.state.setupIndex >= count
                if case .settlement(let v) = action {
                    let amount = engine.state.board.vertices[v].hexes.filter { engine.state.board.hexes[$0].resource != nil }.count
                    XCTAssertEqual(engine.state.players[player].resources.total - before, second ? amount : 0)
                }
                try engine.apply(engine.state.legalActions(for: player).first!, by: player)
            }
            XCTAssertEqual(engine.state.phase, .preRoll)
            XCTAssertEqual(engine.state.active, order[0]); XCTAssertEqual(engine.state.buildings.count, count * 2)
            try engine.state.validate()
        }
    }
    func testRejectedActionIsAtomicIncludingRandomness() throws {
        var engine = GameEngine(state: try fixture())
        let original = engine.state
        XCTAssertThrowsError(try engine.apply(.roll, by: original.active))
        XCTAssertEqual(engine.state, original)
        XCTAssertThrowsError(try engine.apply(.settlement(-1), by: original.active)); XCTAssertEqual(engine.state, original)
    }
    func testExactCostsAndCityReplacement() throws {
        var state = try actionFixture(); state.buildings[0] = Building(owner: 0)
        grant(.city, 0, &state)
        var engine = GameEngine(state: state)
        try engine.apply(.city(0), by: 0)
        XCTAssertEqual(engine.state.score(0), 2); XCTAssertEqual(engine.state.buildingCount(0, city: false), 0)
        XCTAssertEqual(engine.state.players[0].resources.total, 0); XCTAssertEqual(engine.state.bank, Resources(19,19,19,19,19))
        XCTAssertThrowsError(try engine.apply(.city(0), by: 0))
    }
    func testRoadConnectivityAndBlockedBuilding() throws {
        var state = try actionFixture()
        let e = state.board.vertices[0].edges[0], endpoint = state.board.edges[e].other(0)
        state.roads[e] = 0
        let next = state.board.vertices[endpoint].edges.first { $0 != e }!
        XCTAssertTrue(state.canRoad(next, player: 0))
        state.buildings[endpoint] = Building(owner: 1)
        XCTAssertFalse(state.canRoad(next, player: 0))
        state.buildings[endpoint] = Building(owner: 0)
        XCTAssertTrue(state.canRoad(next, player: 0))
    }
    func testDistanceAndSettlementConnection() throws {
        var state = try actionFixture(); state.buildings[0] = Building(owner: 0)
        for e in state.board.vertices[0].edges { XCTAssertFalse(state.canSettle(state.board.edges[e].other(0), player: 1, initial: true)) }
        let candidate = state.board.vertices.indices.first { state.canSettle($0, player: 0, initial: true) }!
        XCTAssertFalse(state.canSettle(candidate, player: 0)); state.roads[state.board.vertices[candidate].edges[0]] = 0
        XCTAssertTrue(state.canSettle(candidate, player: 0))
    }
    func testBankAndPortRatios() throws {
        var state = try actionFixture()
        XCTAssertEqual(state.ratio(0, resource: .ore), 4)
        let generic = state.board.ports.first { $0.resource == nil }!
        state.buildings[state.board.edges[generic.edge].a] = Building(owner: 0)
        XCTAssertEqual(state.ratio(0, resource: .ore), 3)
        state.buildings = [:]
        let specific = state.board.ports.first { $0.resource == .ore }!
        state.roads[specific.edge] = 0; XCTAssertEqual(state.ratio(0, resource: .ore), 4)
        state.buildings[state.board.edges[specific.edge].a] = Building(owner: 0)
        XCTAssertEqual(state.ratio(0, resource: .ore), 2)
        grant(.one(.ore, 2), 0, &state)
        var engine = GameEngine(state: state); try engine.apply(.bank(give: .ore, take: .grain), by: 0)
        XCTAssertEqual(engine.state.players[0].resources, .one(.grain)); try engine.state.validate()
    }
    func testTradeRejectAcceptCounterAndNoGifts() throws {
        var state = try actionFixture(); grant(.one(.wool, 3), 0, &state); grant(.one(.ore, 2), 1, &state)
        var e = GameEngine(state: state)
        XCTAssertThrowsError(try e.apply(.offer(to: 1, give: .one(.wool), take: Resources()), by: 0))
        XCTAssertThrowsError(try e.apply(.offer(to: 0, give: .one(.wool), take: .one(.ore)), by: 0))
        try e.apply(.offer(to: 1, give: .one(.wool), take: .one(.ore)), by: 0)
        XCTAssertThrowsError(try e.apply(.endTurn, by: 0))
        try e.apply(.counter(give: .one(.ore), take: .one(.wool, 2)), by: 1)
        try e.apply(.respond(accept: true), by: 0)
        XCTAssertEqual(e.state.history.last?.otherPlayer, 1)
        XCTAssertEqual(e.state.players[0].resources, Resources(0,0,1,0,1)); XCTAssertEqual(e.state.phase, .actions)
        try e.state.validate()
    }
    func testUnfundedTradeCannotBeAccepted() throws {
        var state = try actionFixture(); grant(.one(.wool), 0, &state)
        var e = GameEngine(state: state)
        try e.apply(.offer(to: 1, give: .one(.wool), take: .one(.ore)), by: 0)
        XCTAssertFalse(e.state.legalActions(for: 1).contains(.respond(accept: true)))
        XCTAssertThrowsError(try e.apply(.respond(accept: true), by: 1))
        try e.apply(.respond(accept: false), by: 1); XCTAssertEqual(e.state.players[0].resources, .one(.wool))
    }
    func testMonopolyAndPlentyAllResources() throws {
        for r in Resource.allCases {
            var state = try actionFixture(); grant(.one(r, 4), 1, &state); grant(.one(r, 2), 2, &state); giveCard(.monopoly, &state)
            var e = GameEngine(state: state); try e.apply(.play(.monopoly), by: 0); try e.apply(.monopoly(r), by: 0)
            XCTAssertEqual(e.state.players[0].resources[r], 6); XCTAssertEqual(e.state.players[1].resources[r], 0)
            var s = try actionFixture(); giveCard(.plenty, &s)
            var p = GameEngine(state: s); try p.apply(.play(.plenty), by: 0); try p.apply(.plenty(.one(r, 2)), by: 0)
            XCTAssertEqual(p.state.players[0].resources[r], 2)
        }
    }
    func testDevelopmentTimingAndBeforeRollReturn() throws {
        var state = try actionFixture(); state.phase = .preRoll; giveCard(.plenty, &state); giveCard(.knight, &state, bought: 1)
        var e = GameEngine(state: state)
        XCTAssertThrowsError(try e.apply(.play(.knight), by: 0))
        try e.apply(.play(.plenty), by: 0); try e.apply(.plenty(Resources(1,1)), by: 0)
        XCTAssertEqual(e.state.phase, .preRoll); XCTAssertThrowsError(try e.apply(.play(.knight), by: 0))
    }
    func testKnightNoDiscardAndRobberMustMove() throws {
        var state = try actionFixture(); grant(.one(.ore, 10), 0, &state); giveCard(.knight, &state)
        var e = GameEngine(state: state); try e.apply(.play(.knight), by: 0)
        XCTAssertEqual(e.state.phase, .robber); XCTAssertTrue(e.state.discards.isEmpty)
        XCTAssertThrowsError(try e.apply(.moveRobber(e.state.robber), by: 0))
        try e.apply(.moveRobber((e.state.robber + 1) % 19), by: 0)
        XCTAssertEqual(e.state.players[0].resources.total, 10)
    }
    func testSevenDiscardsHalfOnlyOnce() throws {
        var state = try actionFixture(); state.phase = .preRoll
        grant(.one(.ore, 9), 0, &state); grant(.one(.wool, 7), 1, &state)
        for seed in UInt64(0)..<1000 {
            var rng = SeededRandom(seed: seed)
            if rng.index(6) + rng.index(6) + 2 == 7 { state.random = SeededRandom(seed: seed); break }
        }
        var e = GameEngine(state: state); try e.apply(.roll, by: 0)
        XCTAssertEqual(e.state.phase, .discard); XCTAssertEqual(e.state.discards, [0: 4])
        XCTAssertThrowsError(try e.apply(.discard(.one(.ore, 3)), by: 0))
        try e.apply(.discard(.one(.ore, 4)), by: 0); XCTAssertEqual(e.state.phase, .robber)
    }
    func testFreeRoadsAndPieceLimits() throws {
        var state = try actionFixture(); state.buildings[0] = Building(owner: 0); giveCard(.roadBuilding, &state)
        var e = GameEngine(state: state); try e.apply(.play(.roadBuilding), by: 0)
        for _ in 0..<2 { let action = e.state.legalActions(for: 0).first { if case .road = $0 { return true }; return false }!; try e.apply(action, by: 0) }
        XCTAssertEqual(e.state.roadCount(0), 2); XCTAssertEqual(e.state.phase, .actions); XCTAssertEqual(e.state.players[0].resources.total, 0)
        state.roads = Dictionary(uniqueKeysWithValues: (0..<15).map { ($0, 0) })
        XCTAssertFalse(state.board.edges.indices.contains { state.canRoad($0, player: 0) })
    }
    func testHiddenVictoryPurchasedThisTurnAndTerminalState() throws {
        var state = try actionFixture()
        // Five VP cards plus four city points gives nine, then a city upgrade reaches ten.
        for _ in 0..<5 { giveCard(.victoryPoint, &state, bought: 1) }
        state.buildings[0] = Building(owner: 0)
        let v = state.board.vertices.indices.first { state.canSettle($0, player: 0, initial: true) }!
        state.buildings[v] = Building(owner: 0, city: true)
        let w = state.board.vertices.indices.first { state.canSettle($0, player: 0, initial: true) }!
        state.buildings[w] = Building(owner: 0)
        grant(.city, 0, &state)
        XCTAssertEqual(state.score(0), 4); XCTAssertEqual(state.score(0, hidden: true), 9)
        var e = GameEngine(state: state); try e.apply(.city(0), by: 0)
        XCTAssertEqual(e.state.winner, 0); XCTAssertEqual(e.state.phase, .gameOver)
        XCTAssertThrowsError(try e.apply(.endTurn, by: 0))
    }
    func testLargestArmyAndTieRetention() throws {
        var s = try actionFixture(); s.players[0].knights = 2; s.players[1].knights = 3; s.largestArmy = 1
        // Move the five already-played cards out of the deck to preserve the physical deck.
        for _ in 0..<5 { s.deck.remove(at: s.deck.firstIndex(of: .knight)!); s.playedCards.append(.knight) }
        giveCard(.knight, &s)
        var e = GameEngine(state: s); try e.apply(.play(.knight), by: 0); XCTAssertEqual(e.state.largestArmy, 1)
    }
    func testSaveRoundTripAndCorruption() throws {
        var e = GameEngine(state: try fixture())
        for _ in 0..<20 {
            let p = e.state.decisionPlayer
            let a = AIPlayer.choose(AIObservation(state: e.state, player: p), difficulty: .medium)
            try e.apply(a, by: p)
            let saved = try SaveData.decode(SaveData(state: e.state).encoded())
            XCTAssertEqual(saved.state, e.state)
        }
        XCTAssertThrowsError(try SaveData.decode(Data("invalid".utf8)))
        var bad = SaveData(state: e.state); bad.version = 99
        XCTAssertThrowsError(try SaveData.decode(JSONEncoder().encode(bad)))
    }
    func testAIHasNoHiddenInformation() throws {
        var a = try actionFixture(); grant(Resources(0,3), 1, &a)
        var b = a; b.players[1].resources = Resources(0,0,0,0,3); b.bank = Resources(19,19,19,19,16)
        // Bank supply is public, so equalize its observable field for this strategy isolation test.
        b.bank = a.bank
        for difficulty in Difficulty.allCases {
            XCTAssertEqual(AIPlayer.choose(AIObservation(state: a, player: 0), difficulty: difficulty), AIPlayer.choose(AIObservation(state: b, player: 0), difficulty: difficulty))
        }
    }
    func testSeededFullGameSmoke() throws {
        for difficulty in Difficulty.allCases {
            var e = GameEngine(state: try fixture(seed: 123))
            var actions = 0
            while e.state.winner == nil && actions < 20_000 {
                let p = e.state.decisionPlayer
                try e.apply(AIPlayer.choose(AIObservation(state: e.state, player: p), difficulty: difficulty), by: p)
                actions += 1
            }
            XCTAssertNotNil(e.state.winner, "\(difficulty) stalled at \(e.state.turn) turns")
            try e.state.validate()
        }
    }
}

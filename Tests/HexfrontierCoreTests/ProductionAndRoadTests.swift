import XCTest
@testable import HexfrontierCore

final class ProductionAndRoadTests: XCTestCase {
    func testRoadTieRetainsHolderAndLongerLoopTransfers() throws {
        var s = try actionFixture()
        let first = s.board.hexes[0].vertices, last = s.board.hexes[18].vertices
        func ring(_ vertices: [Int]) -> [Int] {
            (0..<6).map { i in s.board.vertices[vertices[i]].edges.first { s.board.edges[$0].other(vertices[i]) == vertices[(i + 1) % 6] }! }
        }
        let a = ring(first), b = ring(last)
        for e in a.prefix(5) { s.roads[e] = 0 }
        for e in b.prefix(4) { s.roads[e] = 1 }
        s.longestRoad = 0; s.active = 1; grant(Resources(2,2), 1, &s)
        var engine = GameEngine(state: s)
        try engine.apply(.road(b[4]), by: 1); XCTAssertEqual(engine.state.longestRoad, 0)
        try engine.apply(.road(b[5]), by: 1); XCTAssertEqual(engine.state.longestRoad, 1)
        XCTAssertEqual(engine.state.longestTrail(1), 6)
    }
    private func rollState(_ total: Int, _ state: inout GameState) {
        state.phase = .preRoll
        for seed in UInt64(0)..<10_000 {
            var rng = SeededRandom(seed: seed)
            if rng.index(6) + rng.index(6) + 2 == total { state.random = SeededRandom(seed: seed); return }
        }
        XCTFail("Could not locate deterministic roll")
    }
    func testSettlementCityAndRobberProduction() throws {
        for city in [false, true] { for blocked in [false, true] {
            var s = try actionFixture()
            let h = s.board.hexes.firstIndex { $0.number == 2 }!, tile = s.board.hexes[h], r = tile.resource!
            s.buildings[tile.vertices[0]] = Building(owner: 0, city: city)
            if blocked { s.robber = h }
            rollState(2, &s)
            var e = GameEngine(state: s); try e.apply(.roll, by: 0)
            XCTAssertEqual(e.state.players[0].resources[r], blocked ? 0 : (city ? 2 : 1))
        } }
    }
    func testShortageMultipleRecipientsReceiveNothing() throws {
        var s = try actionFixture()
        let tile = s.board.hexes.first { $0.number == 2 }!, r = tile.resource!
        s.buildings[tile.vertices[0]] = Building(owner: 0); s.buildings[tile.vertices[3]] = Building(owner: 1)
        grant(.one(r, 18), 2, &s); rollState(2, &s)
        var e = GameEngine(state: s); try e.apply(.roll, by: 0)
        XCTAssertEqual(e.state.players[0].resources[r], 0); XCTAssertEqual(e.state.players[1].resources[r], 0); XCTAssertEqual(e.state.bank[r], 1)
    }
    func testSoleRecipientReceivesRemainingSupply() throws {
        var s = try actionFixture()
        let tile = s.board.hexes.first { $0.number == 2 }!, r = tile.resource!
        s.buildings[tile.vertices[0]] = Building(owner: 0, city: true)
        grant(.one(r, 18), 2, &s); rollState(2, &s)
        var e = GameEngine(state: s); try e.apply(.roll, by: 0)
        XCTAssertEqual(e.state.players[0].resources[r], 1); XCTAssertEqual(e.state.bank[r], 0)
    }
    func testRandomTheftEligibilityAndConservation() throws {
        var s = try actionFixture(); s.phase = .robber
        let h = (s.robber + 1) % 19
        s.buildings[s.board.hexes[h].vertices[0]] = Building(owner: 1); grant(Resources(1,1,1,1,1), 1, &s)
        var e = GameEngine(state: s); try e.apply(.moveRobber(h), by: 0)
        XCTAssertEqual(e.state.victims(), [1]); XCTAssertThrowsError(try e.apply(.steal(2), by: 0))
        try e.apply(.steal(1), by: 0); XCTAssertEqual(e.state.players[0].resources.total, 1); XCTAssertEqual(e.state.players[1].resources.total, 4)
        try e.state.validate()
    }
    func testLoopBranchAndOpponentInterruption() throws {
        var s = try actionFixture()
        let h = s.board.hexes.firstIndex { $0.coordinate.radius == 0 }!
        let loop = s.board.edges.indices.filter { s.board.edges[$0].hexes.contains(h) }
        for e in loop { s.roads[e] = 0 }
        XCTAssertEqual(s.longestTrail(0), 6)
        let vertex = s.board.hexes[h].vertices[0]
        let branch = s.board.vertices[vertex].edges.first { !loop.contains($0) }!
        s.roads[branch] = 0; XCTAssertEqual(s.longestTrail(0), 7)
        s.buildings[vertex] = Building(owner: 1)
        XCTAssertEqual(s.longestTrail(0), 6)
        s.buildings[vertex] = Building(owner: 0); XCTAssertEqual(s.longestTrail(0), 7)
    }
    func testBranchesAreNotSummed() throws {
        var s = try actionFixture()
        let v = s.board.vertices.indices.first { s.board.vertices[$0].edges.count == 3 }!
        for e in s.board.vertices[v].edges { s.roads[e] = 0 }
        XCTAssertEqual(s.longestTrail(0), 2)
        s.buildings[v] = Building(owner: 1); XCTAssertEqual(s.longestTrail(0), 1)
    }
    func testRoadAwardClaimAndInvalidation() throws {
        var s = try actionFixture()
        let h = s.board.hexes.firstIndex { $0.coordinate.radius == 0 }!
        let vertices = s.board.hexes[h].vertices
        let edges = (0..<6).map { i in s.board.vertices[vertices[i]].edges.first { s.board.edges[$0].other(vertices[i]) == vertices[(i + 1) % 6] }! }
        for e in edges.prefix(4) { s.roads[e] = 0 }
        grant(.road, 0, &s)
        var engine = GameEngine(state: s); try engine.apply(.road(edges[4]), by: 0)
        XCTAssertEqual(engine.state.longestRoad, 0); XCTAssertEqual(engine.state.score(0), 2)
        s = engine.state; s.active = 1; s.roads[s.board.vertices[vertices[2]].edges.first { !edges.contains($0) }!] = 1
        grant(.settlement, 1, &s)
        engine = GameEngine(state: s); try engine.apply(.settlement(vertices[2]), by: 1)
        XCTAssertNil(engine.state.longestRoad)
    }
    func testExhaustedDevelopmentDeckAndPlentyBank() throws {
        var s = try actionFixture()
        s.playedCards = s.deck; s.deck = []
        grant(.development, 0, &s)
        var e = GameEngine(state: s); XCTAssertThrowsError(try e.apply(.buyCard, by: 0))
        s = try actionFixture(); giveCard(.plenty, &s)
        grant(Resources(19,19,19,19,18), 1, &s)
        e = GameEngine(state: s); try e.apply(.play(.plenty), by: 0)
        XCTAssertThrowsError(try e.apply(.plenty(.one(.ore, 2)), by: 0))
        try e.apply(.plenty(.one(.ore)), by: 0); XCTAssertEqual(e.state.bank.total, 0)
    }
}

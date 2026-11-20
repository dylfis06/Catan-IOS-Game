import XCTest
@testable import HexfrontierCore

final class CounterofferTests: XCTestCase {
    private func pending(all: Bool = false) throws -> GameEngine {
        var state = try actionFixture()
        grant(.one(.lumber, 6), 0, &state)
        grant(.one(.ore, 3), 1, &state)
        grant(.one(.ore, 3), 2, &state)
        var engine = GameEngine(state: state)
        try engine.apply(all ? .offerAll(give: .one(.lumber, 2), take: .one(.ore)) :
            .offer(to: 1, give: .one(.lumber, 2), take: .one(.ore)), by: 0)
        return engine
    }
    func testEquivalenceAccountsForEveryResourceAndParticipantDirection() {
        let original = TradeOffer(proposer: 0, responder: 1, give: Resources(2, 3, 4, 5, 6), take: Resources(7, 8, 9, 10, 11))
        var reverse = TradeOffer(proposer: 1, responder: 0, give: original.take, take: original.give, counters: 2, id: 99)
        XCTAssertTrue(original.isEconomicallyEquivalent(to: reverse))
        XCTAssertTrue(original.isEconomicallyEquivalent(to: original))
        for resource in Resource.allCases {
            var changed = reverse; changed.give[resource] += 1
            XCTAssertFalse(original.isEconomicallyEquivalent(to: changed))
            changed = reverse; changed.take[resource] += 1
            XCTAssertFalse(original.isEconomicallyEquivalent(to: changed))
        }
        reverse.responder = 2
        XCTAssertFalse(original.isEconomicallyEquivalent(to: reverse))
    }
    func testIdenticalCounterAcceptsExactlyOnceWithNormalFeedback() throws {
        var engine = try pending()
        let revision = engine.state.revision
        let events = try engine.apply(.counter(give: .one(.ore), take: .one(.lumber, 2)), by: 1,
            commandID: "same", expectedRevision: revision)
        XCTAssertTrue(events.contains { $0.message == "Accepted the trade" })
        XCTAssertNil(engine.state.trade)
        XCTAssertEqual(engine.state.players[0].resources, Resources(4, 0, 0, 0, 1))
        let completed = engine.state
        XCTAssertTrue(try engine.apply(.counter(give: .one(.ore), take: .one(.lumber, 2)), by: 1, commandID: "same", expectedRevision: revision).isEmpty)
        XCTAssertThrowsError(try engine.apply(.respond(accept: true), by: 1))
        XCTAssertEqual(engine.state, completed)
    }
    func testUnaffordableOriginalNeverAcceptsForEitherParticipant() throws {
        for participant in [0, 1] {
            var state = try pending().state
            state.players[participant].resources = Resources()
            for difficulty in Difficulty.allCases {
                XCTAssertEqual(AIPlayer.counterResponse(AIObservation(state: state, player: 1), give: .one(.ore), take: .one(.lumber, 2)), .respond(accept: false))
                XCTAssertNotEqual(AIPlayer.choose(AIObservation(state: state, player: 1), difficulty: difficulty), .respond(accept: true))
            }
            var engine = GameEngine(state: state)
            XCTAssertThrowsError(try engine.apply(.counter(give: .one(.ore), take: .one(.lumber, 2)), by: 1))
            XCTAssertEqual(engine.state, state)
        }
    }
    func testDifferentQuantitiesAndTypesRemainCounteroffers() throws {
        for requested in [Resources.one(.lumber, 3), .one(.brick)] {
            var engine = try pending()
            try engine.apply(.counter(give: .one(.ore), take: requested), by: 1)
            XCTAssertEqual(engine.state.trade?.take, requested)
            XCTAssertEqual(engine.state.trade?.counters, 1)
            XCTAssertEqual(engine.state.players[0].resources, .one(.lumber, 6))
        }
    }
    func testAllAcceptanceWaitsForOneSelection() throws {
        var engine = try pending(all: true)
        let hands = engine.state.players.map(\.resources)
        try engine.apply(.counter(give: .one(.ore), take: .one(.lumber, 2)), by: 1)
        XCTAssertEqual(engine.state.broadcastTrade?.responses.first?.reply, .accepted)
        XCTAssertEqual(engine.state.players.map(\.resources), hands)
        try engine.apply(.respond(accept: true), by: 2)
        try engine.apply(.chooseTrade(player: 1), by: 0)
        let completed = engine.state
        XCTAssertThrowsError(try engine.apply(.chooseTrade(player: 2), by: 0))
        XCTAssertEqual(engine.state, completed)
        XCTAssertEqual(engine.state.players[2].resources, hands[2])
    }
    func testAllDifficultiesAcceptReasonableOriginalAndNegotiationsTerminate() throws {
        for difficulty in Difficulty.allCases {
            var favorable = try actionFixture()
            favorable.players[0].resources = .one(.lumber, 6)
            favorable.players[1].resources = .one(.ore)
            var proposal = GameEngine(state: favorable)
            try proposal.apply(.offer(to: 1, give: .one(.lumber, 6), take: .one(.ore)), by: 0)
            XCTAssertEqual(AIPlayer.choose(AIObservation(state: proposal.state, player: 1), difficulty: difficulty), .respond(accept: true))
            var engine = try pending()
            let observation = AIObservation(state: engine.state, player: 1)
            XCTAssertEqual(AIPlayer.counterResponse(observation, give: .one(.ore), take: .one(.lumber, 2)), .respond(accept: true))
            var decisions = 0
            while engine.state.phase == .trade && decisions < 6 {
                let player = engine.state.decisionPlayer
                let action = AIPlayer.choose(AIObservation(state: engine.state, player: player), difficulty: difficulty)
                if case .counter(let give, let take) = action {
                    let old = try XCTUnwrap(engine.state.trade)
                    XCTAssertFalse(old.isEconomicallyEquivalent(to: TradeOffer(proposer: player, responder: old.proposer, give: give, take: take)))
                }
                try engine.apply(action, by: player); decisions += 1
            }
            XCTAssertLessThan(decisions, 6)
            XCTAssertEqual(engine.state.phase, .actions)
        }
    }
    func testCounterHistorySuppressesRepeatedTerms() throws {
        var engine = try pending()
        try engine.apply(.counter(give: .one(.ore), take: .one(.lumber, 3)), by: 1)
        try engine.apply(.respond(accept: false), by: 0)
        try engine.apply(.offer(to: 1, give: .one(.lumber, 2), take: .one(.ore)), by: 0)
        let observation = AIObservation(state: engine.state, player: 1)
        XCTAssertEqual(AIPlayer.counterResponse(observation, give: .one(.ore), take: .one(.lumber, 3)), .respond(accept: false))
    }
}

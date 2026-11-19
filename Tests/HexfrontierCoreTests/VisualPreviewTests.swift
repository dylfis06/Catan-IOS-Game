import XCTest
@testable import HexfrontierCore

final class VisualPreviewTests: XCTestCase {
    func testTradeEquationsAndZeroDraft() {
        XCTAssertEqual(InventoryProjection(current: 3, give: 1).equation, "3 − 1 = 2")
        XCTAssertEqual(InventoryProjection(current: 3, give: 2).equation, "3 − 2 = 1")
        XCTAssertEqual(InventoryProjection(current: 3).equation, "3")
        XCTAssertEqual(InventoryProjection(current: 0, receive: 2).equation, "0 + 2 = 2")
        XCTAssertEqual(InventoryProjection(current: 1, receive: 2).equation, "1 + 2 = 3")
        XCTAssertEqual(InventoryProjection(current: 4, give: 2, receive: 1).equation, "4 − 2 + 1 = 3")
    }
    func testQuantityButtonsCannotExceedLiveHandOrGoNegative() {
        for available in [0, 1, 3, 100] {
            var quantity = 0
            for _ in 0..<120 { quantity = InventoryProjection.adjusted(quantity, increment: true, limit: available) }
            XCTAssertEqual(quantity, available)
            for _ in 0..<120 { quantity = InventoryProjection.adjusted(quantity, increment: false, limit: available) }
            XCTAssertEqual(quantity, 0)
        }
        XCTAssertEqual(InventoryProjection.adjusted(3, increment: true, limit: 1), 3)
        XCTAssertEqual(InventoryProjection.adjusted(3, increment: false, limit: 1), 2)
        XCTAssertEqual(InventoryProjection.adjusted(Int.max - 1, increment: true, limit: nil), Int.max - 1)
    }
    func testIncomingUnaffordableOfferAndLiveInventoryChanges() {
        let offer = TradeOffer(proposer: 1, responder: 0, give: .one(.ore, 2), take: .one(.lumber, 3))
        let terms = TradePerspective(offer: offer, viewer: 0)
        let before = InventoryProjection(current: 3, give: terms.give[.lumber])
        let changed = InventoryProjection(current: 1, give: terms.give[.lumber])
        XCTAssertTrue(before.affordable)
        XCTAssertFalse(changed.affordable)
        XCTAssertEqual(changed.equation, "1 − 3 = -2")
        XCTAssertEqual(InventoryProjection(current: 0, receive: terms.receive[.ore]).equation, "0 + 2 = 2")
        XCTAssertNil(InventoryProjection(current: Int.max - 1, receive: 3).result)
    }
    func testProjectionsDoNotMutateMultipleResourcesOrSaveState() throws {
        var state = try actionFixture()
        grant(Resources(3, 2, 1, 4, 0), 0, &state)
        let original = try SaveData(state: state).encoded()
        let outgoing = Resources(1, 2), incoming = Resources(0, 0, 2, 0, 2)
        for resource in Resource.allCases {
            let preview = InventoryProjection(current: state.players[0].resources[resource], give: outgoing[resource], receive: incoming[resource])
            XCTAssertTrue(preview.affordable)
            XCTAssertEqual(preview.result, state.players[0].resources[resource] - outgoing[resource] + incoming[resource])
        }
        XCTAssertEqual(try SaveData.decode(original).state, state)
    }
    func testAllAndCounterofferPreviewUsesHumanPerspective() throws {
        var state = try actionFixture()
        grant(.one(.lumber, 3), 0, &state); grant(.one(.ore, 2), 1, &state)
        var engine = GameEngine(state: state)
        try engine.apply(.offerAll(give: .one(.lumber), take: .one(.ore)), by: 0)
        try engine.apply(.counter(give: .one(.ore, 2), take: .one(.lumber, 2)), by: 1)
        let counter = try XCTUnwrap(engine.state.broadcastTrade?.responses.first?.offer)
        let terms = TradePerspective(offer: counter, viewer: 0)
        XCTAssertEqual(InventoryProjection(current: 3, give: terms.give[.lumber]).equation, "3 − 2 = 1")
        XCTAssertEqual(InventoryProjection(current: 0, receive: terms.receive[.ore]).equation, "0 + 2 = 2")
        XCTAssertEqual(engine.state.players.map(\.resources), state.players.map(\.resources))
    }
    func testSelectionOnlyStopsChosenTargetPulse() {
        let actions: [GameAction] = [.settlement(1), .settlement(3), .settlement(5), .road(2)]
        let first = PlacementPreview(legal: actions, kind: .settlement, selected: .settlement(3))
        XCTAssertEqual(first.targets.count, 3)
        XCTAssertEqual(first.opacity(for: .settlement(3)), 1)
        XCTAssertFalse(first.pulses(.settlement(3), reduceMotion: false))
        XCTAssertTrue(first.pulses(.settlement(1), reduceMotion: false))
        let second = PlacementPreview(legal: actions, kind: .settlement, selected: .settlement(5))
        XCTAssertTrue(second.pulses(.settlement(3), reduceMotion: false))
        XCTAssertFalse(second.pulses(.settlement(5), reduceMotion: false))
        XCTAssertFalse(second.pulses(.settlement(1), reduceMotion: true))
    }
    func testCancelAndChangedLegalityClearSelection() {
        let actions: [GameAction] = [.road(1), .road(2)]
        let cancelled = PlacementPreview(legal: actions, kind: nil, selected: .road(1))
        XCTAssertTrue(cancelled.targets.isEmpty); XCTAssertNil(cancelled.selected)
        let changed = PlacementPreview(legal: [.road(2)], kind: .road, selected: .road(1))
        XCTAssertNil(changed.selected)
        XCTAssertTrue(changed.pulses(.road(2), reduceMotion: false))
    }
    func testAllPlacementKindsUseEngineLegalActionsWithoutSpending() throws {
        for count in [3, 4] {
            var state = try fixture(count)
            let initial = PlacementPreview(legal: state.legalActions(for: state.active), kind: .settlement, selected: nil)
            XCTAssertEqual(initial.targets.map(\.action), state.legalActions(for: state.active))
            var engine = GameEngine(state: state)
            try engine.apply(initial.targets[0].action, by: state.active)
            state = engine.state
            let roads = PlacementPreview(legal: state.legalActions(for: state.active), kind: .road, selected: nil)
            XCTAssertFalse(roads.targets.isEmpty)
            XCTAssertTrue(roads.targets.allSatisfy { $0.kind == .road })
            let hand = state.players[state.active].resources
            _ = PlacementPreview(legal: state.legalActions(for: state.active), kind: .road, selected: roads.targets[0].action)
            XCTAssertEqual(state.players[state.active].resources, hand)
        }
        var state = try actionFixture()
        state.buildings[0] = Building(owner: 0)
        grant(.city, 0, &state)
        let cities = PlacementPreview(legal: state.legalActions(for: 0), kind: .city, selected: .city(0))
        XCTAssertEqual(cities.selected, .city(0))
        state.phase = .freeRoads; state.freeRoads = 2
        let freeRoads = PlacementPreview(legal: state.legalActions(for: 0), kind: .road, selected: nil)
        XCTAssertFalse(freeRoads.targets.isEmpty)
    }
}

import Foundation

public struct GameState: Codable, Equatable, Sendable {
    public var board: Board
    public var players: [Player]
    public var bank: BankSupply { .unlimited }
    public var tradeAttempts: [TradeAttempt]?
    public var lastCommandID: String?
    public var buildings: [Int: Building] = [:]
    public var roads: [Int: Int] = [:]
    public var random: SeededRandom
    public var deck: [DevelopmentCard]
    public var playedCards: [DevelopmentCard] = []
    public var active: Int
    public var phase: Phase = .setupSettlement
    public var returnPhase: Phase = .actions
    public var setupOrder: [Int]
    public var setupIndex = 0
    public var lastSettlement: Int?
    public var turn = 0
    public var dice: [Int] = []
    public var robber: Int
    public var discards: [Int: Int] = [:]
    public var freeRoads = 0
    public var playedDevelopment = false
    public var longestRoad: Int?
    public var largestArmy: Int?
    public var winner: Int?
    public var broadcastTrade: BroadcastTrade?
    public var trade: TradeOffer?
    public var offersThisTurn = 0
    public var history: [GameEvent] = []
    public var revision = 0
    public var seed: UInt64

    public init(players: [Player], seed: UInt64, mode: BoardMode = .balanced) throws {
        guard (3...4).contains(players.count) else { throw RuleError("Choose three or four players.") }
        self.players = players; self.seed = seed
        var rng = SeededRandom(seed: seed)
        board = Board.generate(random: &rng, mode: mode)
        robber = board.hexes.firstIndex { $0.resource == nil }!
        deck = Array(repeating: .knight, count: 14) + Array(repeating: .victoryPoint, count: 5)
            + Array(repeating: .roadBuilding, count: 2) + Array(repeating: .monopoly, count: 2) + Array(repeating: .plenty, count: 2)
        rng.shuffle(&deck)
        let startingPlayer = rng.index(players.count)
        active = startingPlayer
        let order = (0..<players.count).map { (startingPlayer + $0) % players.count }
        setupOrder = order + order.reversed()
        random = rng
    }
    public var decisionPlayer: Int {
        if phase == .discard { return discards.keys.sorted().first ?? active }
        if phase == .trade { return trade?.responder ?? active }
        return active
    }
    public func score(_ player: Int, hidden: Bool = false) -> Int {
        buildings.values.filter { $0.owner == player }.reduce(0) { $0 + ($1.city ? 2 : 1) }
        + (longestRoad == player ? 2 : 0) + (largestArmy == player ? 2 : 0)
        + (hidden ? players[player].cards.filter { $0.kind == .victoryPoint }.count : 0)
    }
    public func roadCount(_ player: Int) -> Int { roads.values.filter { $0 == player }.count }
    public func buildingCount(_ player: Int, city: Bool) -> Int { buildings.values.filter { $0.owner == player && $0.city == city }.count }
    public func ratio(_ player: Int, resource: Resource) -> Int {
        var ratio = 4
        for port in board.ports {
            let e = board.edges[port.edge]
            if buildings[e.a]?.owner == player || buildings[e.b]?.owner == player {
                if port.resource == resource { ratio = 2 } else if port.resource == nil { ratio = min(ratio, 3) }
            }
        }
        return ratio
    }
    public func canSettle(_ v: Int, player: Int, initial: Bool = false) -> Bool {
        guard board.vertices.indices.contains(v), buildings[v] == nil, buildingCount(player, city: false) < 5 else { return false }
        guard board.vertices[v].edges.allSatisfy({ buildings[board.edges[$0].other(v)] == nil }) else { return false }
        return initial || board.vertices[v].edges.contains { roads[$0] == player }
    }
    public func canRoad(_ e: Int, player: Int, initial: Bool = false) -> Bool {
        guard board.edges.indices.contains(e), roads[e] == nil, roadCount(player) < 15 else { return false }
        let edge = board.edges[e]
        if initial { return edge.a == lastSettlement || edge.b == lastSettlement }
        return [edge.a, edge.b].contains { v in
            if let building = buildings[v] { return building.owner == player }
            return board.vertices[v].edges.contains { roads[$0] == player }
        }
    }
    public func victims(on hex: Int? = nil) -> [Int] {
        let h = hex ?? robber
        guard board.hexes.indices.contains(h) else { return [] }
        return Array(Set(board.hexes[h].vertices.compactMap { buildings[$0]?.owner }))
            .filter { $0 != active && players[$0].resources.total > 0 }.sorted()
    }
    public func longestTrail(_ player: Int) -> Int {
        LongestRoadCalculator.length(player: player, board: board, roads: roads, buildings: buildings)
    }
    public func playableCards(_ player: Int) -> [DevelopmentCard] {
        guard player == active, !playedDevelopment, phase == .preRoll || phase == .actions else { return [] }
        return DevelopmentCard.allCases.filter { kind in kind != .victoryPoint && players[player].cards.contains { $0.kind == kind && $0.boughtOnTurn < turn } }
    }
    /// Finite direct actions; resource selections and negotiated offers are validated by apply.
    public func legalActions(for player: Int) -> [GameAction] {
        guard winner == nil, player == decisionPlayer else { return [] }
        let hand = players[player].resources
        switch phase {
        case .setupSettlement: return board.vertices.indices.filter { canSettle($0, player: player, initial: true) }.map(GameAction.settlement)
        case .setupRoad: return board.edges.indices.filter { canRoad($0, player: player, initial: true) }.map(GameAction.road)
        case .preRoll: return [.roll] + playableCards(player).map(GameAction.play)
        case .robber: return board.hexes.indices.filter { $0 != robber }.map(GameAction.moveRobber)
        case .steal: return victims().map(GameAction.steal)
        case .freeRoads: return board.edges.indices.filter { canRoad($0, player: player) }.map(GameAction.road) + [.finishRoads]
        case .monopoly: return Resource.allCases.map(GameAction.monopoly)
        case .plenty:
            var result: [GameAction] = []
            for r in Resource.allCases {
                for t in Resource.allCases where t.rawValue >= r.rawValue { result.append(.plenty(.one(r) + .one(t))) }
            }
            return result
        case .trade:
            if let broadcastTrade, broadcastTrade.complete {
                return [.cancelTrade] + broadcastTrade.responses.filter {
                    $0.reply != .declined && canAfford($0.offer)
                }.map { .chooseTrade(player: $0.player) }
            }
            guard let trade else { return [] }
            var actions: [GameAction] = [.respond(accept: false)]
            if canAfford(trade) { actions.append(.respond(accept: true)) }
            return actions
        case .actions:
            var actions: [GameAction] = [.endTurn]
            if hand.contains(.road) { actions += board.edges.indices.filter { canRoad($0, player: player) }.map(GameAction.road) }
            if hand.contains(.settlement) { actions += board.vertices.indices.filter { canSettle($0, player: player) }.map(GameAction.settlement) }
            if hand.contains(.city), buildingCount(player, city: true) < 4 {
                actions += buildings.keys.sorted().filter { buildings[$0]?.owner == player && buildings[$0]?.city == false }.map(GameAction.city)
            }
            if hand.contains(.development), !deck.isEmpty { actions.append(.buyCard) }
            for r in Resource.allCases where hand[r] >= ratio(player, resource: r) {
                for s in Resource.allCases where s != r { actions.append(.bank(give: r, take: s)) }
            }
            return actions + playableCards(player).map(GameAction.play)
        case .discard, .gameOver: return []
        }
    }
    public func canAfford(_ offer: TradeOffer) -> Bool {
        players.indices.contains(offer.proposer) && players.indices.contains(offer.responder)
            && offer.give.isValid && offer.take.isValid
            && players[offer.proposer].resources.contains(offer.give)
            && players[offer.responder].resources.contains(offer.take)
    }
    public func validate(includeBoard: Bool = true) throws {
        guard (3...4).contains(players.count), players.indices.contains(active), board.hexes.count == 19,
              board.vertices.count == 54, board.edges.count == 72, board.ports.count == 9,
              board.hexes.indices.contains(robber), players.allSatisfy({ $0.resources.isValid }) else { throw RuleError("Invalid game state.") }
        if includeBoard { try board.validate() }
        guard turn >= 0, revision >= 0, (0...8).contains(offersThisTurn), (0...2).contains(freeRoads),
              setupOrder.count == players.count * 2, setupOrder.allSatisfy({ players.indices.contains($0) }),
              (0...setupOrder.count).contains(setupIndex),
              [longestRoad, largestArmy, winner].compactMap({ $0 }).allSatisfy({ players.indices.contains($0) }),
              discards.allSatisfy({ players.indices.contains($0.key) && $0.value > 0 && $0.value <= players[$0.key].resources.total }),
              dice.isEmpty || dice.count == 2 && dice.allSatisfy({ (1...6).contains($0) }),
              players.allSatisfy({ $0.knights >= 0 && $0.cards.allSatisfy({ $0.boughtOnTurn >= 0 && $0.boughtOnTurn <= turn }) })
        else { throw RuleError("Invalid saved turn or decision.") }
        if let v = lastSettlement, !board.vertices.indices.contains(v) { throw RuleError("Invalid setup intersection.") }
        if phase == .setupRoad && lastSettlement == nil { throw RuleError("Missing setup intersection.") }
        if phase == .discard && discards.isEmpty { throw RuleError("Missing discard decisions.") }
        if phase == .steal && victims().isEmpty { throw RuleError("No eligible theft victim.") }
        if (phase == .gameOver) != (winner != nil) { throw RuleError("Inconsistent game outcome.") }
        if phase == .trade && !(broadcastTrade?.complete ?? false) {
            guard let trade, players.indices.contains(trade.proposer), players.indices.contains(trade.responder),
                  trade.proposer != trade.responder, trade.proposer == active || trade.responder == active,
                  trade.give.isValid, trade.take.isValid, trade.give.total > 0, trade.take.total > 0,
                  (0...2).contains(trade.counters) else { throw RuleError("Invalid saved trade.") }
        } else if trade != nil { throw RuleError("Trade exists outside its response phase.") }
        if let group = broadcastTrade {
            let recipients = players.indices.filter { $0 != active }
            guard phase == .trade, group.proposer == active, group.recipients == recipients,
                  group.responses.count <= recipients.count,
                  group.responses.map(\.player) == Array(recipients.prefix(group.responses.count)),
                  group.give.isValid, group.take.isValid, group.give.total > 0, group.take.total > 0,
                  Resource.allCases.allSatisfy({ group.give[$0] == 0 || group.take[$0] == 0 })
            else { throw RuleError("Invalid broadcast trade.") }
            for response in group.responses {
                let offer = response.offer
                let original = TradeOffer(proposer: active, responder: response.player, give: group.give, take: group.take, id: group.id)
                guard (response.reply == .countered
                       ? offer.proposer == response.player && offer.responder == active && offer.counters == 1
                       : offer == original),
                      offer.id == group.id, offer.give.isValid, offer.take.isValid, offer.give.total > 0, offer.take.total > 0,
                      Resource.allCases.allSatisfy({ offer.give[$0] == 0 || offer.take[$0] == 0 })
                else { throw RuleError("Invalid broadcast response.") }
            }
            if !group.complete {
                guard trade == TradeOffer(proposer: active, responder: recipients[group.responses.count], give: group.give, take: group.take, id: group.id)
                else { throw RuleError("Invalid broadcast recipient.") }
            }
        }
        if let attempts = tradeAttempts {
            guard attempts.count <= 32, attempts.allSatisfy({ players.indices.contains($0.proposer)
                && players.indices.contains($0.responder) && $0.proposer != $0.responder
                && $0.turn >= 0 && $0.turn <= turn && $0.give.isValid && $0.take.isValid })
            else { throw RuleError("Invalid saved trade memory.") }
        }
        guard history.allSatisfy({ players.indices.contains($0.player) && ($0.otherPlayer.map { players.indices.contains($0) } ?? true) }) else { throw RuleError("Invalid journal player.") }
        guard deck.count + playedCards.count + players.reduce(0, { $0 + $1.cards.count }) == 25 else { throw RuleError("Development deck conservation failed.") }
        let allCards = deck + playedCards + players.flatMap { $0.cards.map(\.kind) }
        for kind in DevelopmentCard.allCases {
            let expected = kind == .knight ? 14 : (kind == .victoryPoint ? 5 : 2)
            guard allCards.filter({ $0 == kind }).count == expected else { throw RuleError("Invalid development card distribution.") }
        }
        guard roads.allSatisfy({ board.edges.indices.contains($0.key) && players.indices.contains($0.value) }),
              buildings.allSatisfy({ board.vertices.indices.contains($0.key) && players.indices.contains($0.value.owner) }) else { throw RuleError("Invalid piece ownership.") }
        for p in players.indices {
            guard roadCount(p) <= 15, buildingCount(p, city: false) <= 5, buildingCount(p, city: true) <= 4 else { throw RuleError("Piece supply exhausted.") }
        }
        for v in buildings.keys where board.vertices[v].edges.contains(where: { buildings[board.edges[$0].other(v)] != nil }) { throw RuleError("Settlement distance violated.") }
    }
}

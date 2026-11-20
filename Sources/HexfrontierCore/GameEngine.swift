import Foundation

public struct GameEngine: Sendable {
    public private(set) var state: GameState
    private var validatedBoard = false
    public init(state: GameState) { self.state = state }

    /// Transaction boundary: failed commands leave all state, including RNG, unchanged.
    @discardableResult public mutating func apply(_ action: GameAction, by player: Int, commandID: String? = nil, expectedRevision: Int? = nil, expectedTradeID: Int? = nil) throws -> [GameEvent] {
        if let commandID, state.lastCommandID == commandID { return [] }
        if let expectedRevision, state.revision != expectedRevision { throw RuleError("That command belongs to an earlier game state.") }
        if let expectedTradeID, (state.broadcastTrade?.id ?? state.trade?.id) != expectedTradeID {
            throw RuleError("That trade proposal is no longer pending.")
        }
        var candidate = self
        if !candidate.validatedBoard { try candidate.state.validate(); candidate.validatedBoard = true }
        let events = try candidate.commit(action, by: player)
        candidate.state.lastCommandID = commandID
        try candidate.state.validate(includeBoard: false)
        self = candidate
        return events
    }
    private mutating func commit(_ action: GameAction, by p: Int) throws -> [GameEvent] {
        guard state.winner == nil, state.players.indices.contains(p), p == state.decisionPlayer else { throw RuleError("It is not your decision right now.") }
        var events: [GameEvent] = []
        func require(_ condition: Bool, _ message: String = "That action is unavailable in this phase.") throws { if !condition { throw RuleError(message) } }
        let phase = state.phase
        switch action {
        case .settlement(let v):
            try require(phase == .setupSettlement || phase == .actions)
            try require(state.canSettle(v, player: p, initial: phase == .setupSettlement), "Choose an empty intersection, two edges from every building, connected to your road.")
            if phase == .actions { try pay(.settlement, player: p) }
            state.buildings[v] = Building(owner: p)
            if phase == .setupSettlement {
                state.lastSettlement = v; state.phase = .setupRoad
                if state.setupIndex >= state.players.count {
                    for h in state.board.vertices[v].hexes { if let r = state.board.hexes[h].resource { transferFromBank(.one(r), to: p) } }
                }
            }
            events.append(GameEvent(.build, p, "Built a settlement", location: v))
        case .road(let e):
            try require(phase == .setupRoad || phase == .actions || phase == .freeRoads)
            try require(state.canRoad(e, player: p, initial: phase == .setupRoad), "That road is occupied, disconnected, or blocked.")
            if phase == .actions { try pay(.road, player: p) }
            state.roads[e] = p
            if phase == .setupRoad {
                state.setupIndex += 1
                if state.setupIndex == state.setupOrder.count { state.active = state.setupOrder[0]; state.phase = .preRoll; state.turn = 1 }
                else { state.active = state.setupOrder[state.setupIndex]; state.phase = .setupSettlement }
            } else if phase == .freeRoads {
                state.freeRoads -= 1
                if state.freeRoads == 0 || !state.board.edges.indices.contains(where: { state.canRoad($0, player: p) }) { state.phase = state.returnPhase }
            }
            events.append(GameEvent(.build, p, "Built a road", location: e))
        case .city(let v):
            try require(phase == .actions)
            try require(state.buildings[v] == Building(owner: p), "Upgrade one of your settlements.")
            try require(state.buildingCount(p, city: true) < 4, "All four cities are in use.")
            try pay(.city, player: p); state.buildings[v]?.city = true
            events.append(GameEvent(.build, p, "Upgraded a city", location: v))
        case .roll:
            try require(phase == .preRoll)
            state.dice = [state.random.index(6) + 1, state.random.index(6) + 1]
            let sum = state.dice.reduce(0, +)
            events.append(GameEvent(.dice, p, "Rolled \(state.dice[0]) + \(state.dice[1]) = \(sum)"))
            if sum == 7 {
                state.discards = [:]
                for i in state.players.indices where state.players[i].resources.total > 7 { state.discards[i] = state.players[i].resources.total / 2 }
                state.returnPhase = .actions; state.phase = state.discards.isEmpty ? .robber : .discard
            } else { events += produce(sum); state.phase = .actions }
        case .discard(let cards):
            try require(phase == .discard)
            try require(cards.isValid && cards.total == state.discards[p] && state.players[p].resources.contains(cards), "Select exactly the required number of cards from your hand.")
            try pay(cards, player: p); state.discards.removeValue(forKey: p)
            if state.discards.isEmpty { state.phase = .robber }
            events.append(GameEvent(.discard, p, "Returned \(cards.total) cards to the bank"))
        case .moveRobber(let h):
            try require(phase == .robber)
            try require(state.board.hexes.indices.contains(h) && h != state.robber, "Move the robber to a different terrain.")
            state.robber = h
            state.phase = state.victims().isEmpty ? state.returnPhase : .steal
            events.append(GameEvent(.robber, p, "Moved the robber", location: h))
        case .steal(let victim):
            try require(phase == .steal && state.victims().contains(victim), "Choose an adjacent opponent with resource cards.")
            var draw = state.random.index(state.players[victim].resources.total)
            var resource = Resource.ore
            for r in Resource.allCases {
                if draw < state.players[victim].resources[r] { resource = r; break }
                draw -= state.players[victim].resources[r]
            }
            state.players[victim].resources[resource] -= 1; state.players[p].resources[resource] += 1
            state.phase = state.returnPhase
            events.append(GameEvent(.theft, p, "Took one concealed card from \(state.players[victim].name)"))
        case .buyCard:
            try require(phase == .actions && !state.deck.isEmpty, "The development deck is empty or unavailable.")
            try pay(.development, player: p)
            state.players[p].cards.append(HeldCard(state.deck.removeLast(), turn: state.turn))
            events.append(GameEvent(.card, p, "Drew a development card"))
        case .play(let kind):
            try require(state.playableCards(p).contains(kind), "Play one older development card per turn.")
            let index = state.players[p].cards.firstIndex { $0.kind == kind && $0.boughtOnTurn < state.turn }!
            state.players[p].cards.remove(at: index); state.playedCards.append(kind)
            state.playedDevelopment = true; state.returnPhase = phase
            switch kind {
            case .knight: state.players[p].knights += 1; state.phase = .robber
            case .roadBuilding:
                state.freeRoads = min(2, 15 - state.roadCount(p)); state.phase = .freeRoads
                if state.freeRoads == 0 || !state.board.edges.indices.contains(where: { state.canRoad($0, player: p) }) { state.phase = phase }
            case .monopoly: state.phase = .monopoly
            case .plenty: state.phase = .plenty
            case .victoryPoint: throw RuleError("Victory points are scored automatically.")
            }
            events.append(GameEvent(.card, p, "Played \(kind.name)"))
        case .monopoly(let resource):
            try require(phase == .monopoly)
            for i in state.players.indices where i != p {
                state.players[p].resources = state.players[p].resources + .one(resource, state.players[i].resources[resource])
                try require(state.players[p].resources.isValid, "Resource quantities exceed supported integer precision.")
                state.players[i].resources[resource] = 0
            }
            state.phase = state.returnPhase
            events.append(GameEvent(.card, p, "Collected all opponentsâ€™ \(resource.name)"))
        case .plenty(let cards):
            try require(phase == .plenty)
            try require(cards.isValid && cards.total == 2, "Choose exactly two resources from the unlimited bank.")
            transferFromBank(cards, to: p); state.phase = state.returnPhase
            events.append(GameEvent(.card, p, "Selected \(cards.description)"))
        case .finishRoads:
            try require(phase == .freeRoads); state.freeRoads = 0; state.phase = state.returnPhase
        case .bank(let give, let take):
            try require(phase == .actions && give != take)
            let cost = Resources.one(give, state.ratio(p, resource: give))
            try pay(cost, player: p); transferFromBank(.one(take), to: p)
            events.append(GameEvent(.trade, p, "Traded \(cost.description) for 1 \(take.name)"))
        case .offer(let other, let give, let take):
            try require(phase == .actions && state.offersThisTurn < 8, "Finish the current trade; at most eight offers are allowed per turn.")
            try validateTrade(TradeOffer(proposer: p, responder: other, give: give, take: take), requireReceiver: false)
            state.trade = TradeOffer(proposer: p, responder: other, give: give, take: take, id: state.revision + 1)
            rememberOffer(proposer: p, responder: other, give: give, take: take)
            state.offersThisTurn += 1; state.phase = .trade
            events.append(GameEvent(.trade, p, "Offered \(give.description) for \(take.description) to \(state.players[other].name)"))
        case .offerAll(let give, let take):
            try require(phase == .actions && state.offersThisTurn < 8)
            let recipients = state.players.indices.filter { $0 != p }
            let offer = TradeOffer(proposer: p, responder: recipients[0], give: give, take: take, id: state.revision + 1)
            try validateTrade(offer, requireReceiver: false)
            state.broadcastTrade = BroadcastTrade(id: state.revision + 1, proposer: p, give: give, take: take, recipients: recipients)
            state.trade = offer; state.phase = .trade; state.offersThisTurn += 1
            events.append(GameEvent(.trade, p, "Offered \(give.description) for \(take.description) to all rivals"))
        case .chooseTrade(let player):
            try require(phase == .trade)
            guard let group = state.broadcastTrade, group.complete,
                  let response = group.responses.first(where: { $0.player == player && $0.reply != .declined })
            else { throw RuleError("No accepted offer or counteroffer is available from that rival.") }
            try exchange(response.offer)
            state.broadcastTrade = nil; state.trade = nil; state.phase = .actions
            events.append(GameEvent(.trade, p, "Accepted the trade", otherPlayer: player))
        case .cancelTrade:
            try require(phase == .trade && state.broadcastTrade?.complete == true)
            state.broadcastTrade = nil; state.trade = nil; state.phase = .actions
            events.append(GameEvent(.trade, p, "Closed all trade responses without exchanging resources"))
        case .respond(let accept):
            try require(phase == .trade)
            guard let offer = state.trade else { throw RuleError("No trade is pending.") }
            if state.broadcastTrade != nil {
                if accept { try validateTrade(offer, requireReceiver: true) }
                recordResponse(player: p, reply: accept ? .accepted : .declined, offer: offer)
            } else {
                if accept { try exchange(offer) }
                state.trade = nil; state.phase = .actions
            }
            events.append(GameEvent(.trade, p, accept ? (state.broadcastTrade != nil ? "Accepted proposal; awaiting selection" : "Accepted the trade") : "Declined the trade", otherPlayer: offer.proposer))
        case .counter(let give, let take):
            try require(phase == .trade)
            guard let old = state.trade else { throw RuleError("No trade is pending.") }
            let offer = TradeOffer(proposer: p, responder: old.proposer, give: give, take: take, counters: old.counters + 1, id: old.id)
            if offer.isEconomicallyEquivalent(to: old) {
                return try commit(.respond(accept: true), by: p)
            }
            guard old.counters < 2 else { throw RuleError("No further counteroffers are allowed.") }
            try validateTrade(offer, requireReceiver: false)
            rememberOffer(proposer: p, responder: old.proposer, give: give, take: take)
            if state.broadcastTrade != nil { recordResponse(player: p, reply: .countered, offer: offer) }
            else { state.trade = offer }
            events.append(GameEvent(.trade, p, "Counteroffered \(give.description) for \(take.description)"))
        case .endTurn:
            try require(phase == .actions)
            state.active = (p + 1) % state.players.count; state.turn += 1; state.phase = .preRoll
            state.playedDevelopment = false; state.offersThisTurn = 0; state.dice = []
            events.append(GameEvent(.turn, state.active, "Began a new turn"))
        }
        let oldRoad = state.longestRoad, oldArmy = state.largestArmy
        if case .road = action { recalculateRoad() }
        if case .settlement = action { recalculateRoad() }
        state.largestArmy = award(state.players.map(\.knights), minimum: 3, holder: state.largestArmy)
        if oldRoad != state.longestRoad { events.append(GameEvent(.award, state.longestRoad ?? p, state.longestRoad == nil ? "Longest Road is unclaimed" : "Claimed Longest Road")) }
        if oldArmy != state.largestArmy { events.append(GameEvent(.award, state.largestArmy ?? p, "Claimed Largest Army")) }
        if state.turn > 0 && state.score(state.active, hidden: true) >= 10 {
            state.winner = state.active; state.phase = .gameOver
            events.append(GameEvent(.victory, state.active, "Reached ten victory points"))
        }
        state.revision += 1
        for i in events.indices {
            events[i].id = "\(state.seed):\(state.revision):\(i)"
            if events[i].kind == .dice { events[i].dice = state.dice }
        }
        state.history += events
        return events
    }
    private mutating func rememberOffer(proposer: Int, responder: Int, give: Resources, take: Resources) {
        var attempts = state.tradeAttempts ?? []
        attempts.append(TradeAttempt(proposer: proposer, responder: responder, give: give, take: take, turn: state.turn))
        state.tradeAttempts = Array(attempts.suffix(32))
    }
    private mutating func exchange(_ offer: TradeOffer) throws {
        try validateTrade(offer, requireReceiver: true)
        state.players[offer.proposer].resources = state.players[offer.proposer].resources - offer.give + offer.take
        state.players[offer.responder].resources = state.players[offer.responder].resources - offer.take + offer.give
    }
    private mutating func recordResponse(player: Int, reply: BroadcastTrade.Reply, offer: TradeOffer) {
        guard var group = state.broadcastTrade else { return }
        group.responses.append(.init(player: player, reply: reply, offer: offer))
        state.broadcastTrade = group
        state.trade = group.complete ? nil : TradeOffer(proposer: group.proposer,
            responder: group.recipients[group.responses.count], give: group.give, take: group.take, id: group.id)
    }
    private mutating func recalculateRoad() { state.longestRoad = award(state.players.indices.map { state.longestTrail($0) }, minimum: 5, holder: state.longestRoad) }
    private func award(_ values: [Int], minimum: Int, holder: Int?) -> Int? {
        let best = values.max() ?? 0
        guard best >= minimum else { return nil }
        if let holder, values[holder] == best { return holder }
        let leaders = values.indices.filter { values[$0] == best }
        return leaders.count == 1 ? leaders[0] : nil
    }
    private mutating func pay(_ cards: Resources, player: Int) throws {
        guard cards.isValid && state.players[player].resources.contains(cards) else { throw RuleError("Not enough resources. Cost: \(cards.description).") }
        state.players[player].resources = state.players[player].resources - cards
    }
    private mutating func transferFromBank(_ cards: Resources, to player: Int) {
        state.players[player].resources = state.players[player].resources + cards
    }
    private func validateTrade(_ offer: TradeOffer, requireReceiver: Bool) throws {
        guard state.players.indices.contains(offer.proposer), state.players.indices.contains(offer.responder), offer.proposer != offer.responder,
              offer.proposer == state.active || offer.responder == state.active,
              offer.give.isValid, offer.take.isValid, offer.give.total > 0, offer.take.total > 0,
              Resource.allCases.allSatisfy({ offer.give[$0] == 0 || offer.take[$0] == 0 }),
              state.players[offer.proposer].resources.contains(offer.give),
              !requireReceiver || state.players[offer.responder].resources.contains(offer.take)
        else { throw RuleError("Trade resources must be owned, different on each side, and exchanged with the active player.") }
    }
    private mutating func produce(_ roll: Int) -> [GameEvent] {
        var entitlement = Array(repeating: Resources(), count: state.players.count)
        for h in state.board.hexes.indices where h != state.robber && state.board.hexes[h].number == roll {
            guard let r = state.board.hexes[h].resource else { continue }
            for v in state.board.hexes[h].vertices { if let b = state.buildings[v] { entitlement[b.owner][r] += b.city ? 2 : 1 } }
        }
        var events: [GameEvent] = []
        for p in state.players.indices where entitlement[p].total > 0 {
            transferFromBank(entitlement[p], to: p)
            var event = GameEvent(.production, p, "Produced \(entitlement[p].description)")
            event.resources = entitlement[p]; events.append(event)
        }
        return events
    }
}

import Foundation

/// The sole input to a strategy. Hidden hands, deck order and engine RNG never cross this boundary.
public struct AIObservation: Sendable {
    public let player: Int
    public let board: Board
    public let buildings: [Int: Building]
    public let roads: [Int: Int]
    public let hand: Resources
    public let recentOffers: [TradeAttempt]
    public let phase: Phase
    public let legal: [GameAction]
    public let scores: [Int]
    public let handSizes: [Int]
    public let knights: [Int]
    public let active: Int
    public let robber: Int
    public let discardCount: Int
    public let trade: TradeOffer?
    public let offersThisTurn: Int
    public let turn: Int
    public let revision: Int
    public let ratios: [Int]
    public let ownScore: Int
    public let longestRoadHolder: Int?
    public let roadLengths: [Int]
    public init(state: GameState, player: Int) {
        self.player = player; board = state.board; buildings = state.buildings; roads = state.roads
        hand = state.players[player].resources; recentOffers = state.tradeAttempts ?? []; phase = state.phase
        legal = state.legalActions(for: player); scores = state.players.indices.map { state.score($0) }
        handSizes = state.players.map { $0.resources.total }; knights = state.players.map(\.knights)
        active = state.active; robber = state.robber; discardCount = state.discards[player] ?? 0
        trade = state.trade; offersThisTurn = state.offersThisTurn; turn = state.turn; revision = state.revision
        ratios = Resource.allCases.map { state.ratio(player, resource: $0) }; ownScore = state.score(player, hidden: true)
        longestRoadHolder = state.longestRoad; roadLengths = state.players.indices.map { state.longestTrail($0) }
    }
}

public enum AIPlayer {
    /// Shared final gate for generated terms; legal acceptance includes both players' affordability.
    static func counterResponse(_ o: AIObservation, give: Resources, take: Resources) -> GameAction {
        guard let original = o.trade else { return .respond(accept: false) }
        let proposed = TradeOffer(proposer: o.player, responder: original.proposer, give: give, take: take)
        if proposed.isEconomicallyEquivalent(to: original) {
            return .respond(accept: o.legal.contains(.respond(accept: true)))
        }
        guard original.counters < 2, o.hand.contains(give),
              !o.recentOffers.contains(where: {
                  o.turn - $0.turn <= o.scores.count * 3 && proposed.isEconomicallyEquivalent(to:
                    TradeOffer(proposer: $0.proposer, responder: $0.responder, give: $0.give, take: $0.take))
              }) else { return .respond(accept: false) }
        return .counter(give: give, take: take)
    }
    public static func choose(_ o: AIObservation, difficulty: Difficulty) -> GameAction {
        var random = SeededRandom(seed: UInt64(o.revision &* 31 &+ o.player &* 997 &+ 1))
        let production = expectedProduction(o)
        let target = plannedCost(o, difficulty: difficulty)
        func value(_ r: Resource) -> Double {
            let deficit = max(0, target[r] - o.hand[r])
            return 1 + Double(deficit) * 1.7 + 1 / (1 + production[r.rawValue] * 12)
        }
        switch o.phase {
        case .discard:
            var discard = Resources(), remaining = o.hand
            for _ in 0..<o.discardCount {
                let candidates = Resource.allCases.filter { remaining[$0] > 0 }
                let r = difficulty == .easy ? candidates[random.index(candidates.count)] : candidates.min {
                    value($0) - Double(remaining[$0]) * 0.8 < value($1) - Double(remaining[$1]) * 0.8
                }!
                discard[r] += 1; remaining[r] -= 1
            }
            return .discard(discard)
        case .trade:
            if o.legal.contains(.cancelTrade) {
                return o.legal.first { if case .chooseTrade = $0 { return true }; return false } ?? .cancelTrade
            }
            guard let offer = o.trade, o.hand.contains(offer.take) else { return .respond(accept: false) }
            let gain = Resource.allCases.reduce(0.0) { $0 + Double(offer.give[$1]) * value($1) }
            let loss = Resource.allCases.reduce(0.0) { $0 + Double(offer.take[$1]) * value($1) }
            let danger = o.scores[offer.proposer] >= 8 && difficulty != .easy
            let after = o.hand - offer.take + offer.give
            let enablesBuild = !o.hand.contains(target) && after.contains(target)
            if o.legal.contains(.respond(accept: true)) && (!danger || o.ownScore >= 9 && enablesBuild) && gain >= loss * (difficulty == .easy ? 0.8 : 1.04) {
                return .respond(accept: true)
            }
            if difficulty != .easy && offer.counters == 0 && !danger {
                var request = offer.give
                if let r = Resource.allCases.filter({ offer.give[$0] > 0 && offer.give[$0] < Int.max - 1 }).max(by: { value($0) < value($1) }) {
                    request[r] += 1
                    return counterResponse(o, give: offer.take, take: request)
                }
            }
            return .respond(accept: false)
        default: break
        }
        guard !o.legal.isEmpty else { return .endTurn }
        var ranked: [(GameAction, Double)] = []
        for action in o.legal {
            var score = -100.0
            switch action {
            case .settlement(let v):
                score = 90 + siteValue(v, o, difficulty: difficulty, production: production)
                if o.ownScore >= 9 { score += 10_000 }
            case .city(let v):
                score = 85 + siteValue(v, o, difficulty: difficulty, production: production) * 1.3
                if o.ownScore >= 9 { score += 10_000 }
            case .road(let e):
                let cost = routeValue(e, o, difficulty: difficulty, production: production)
                score = (o.phase == .setupRoad || o.phase == .freeRoads) ? cost + 30 : cost
                if difficulty == .easy { score = 12 + Double(random.index(20)) }
                if difficulty == .hard {
                    var futureRoads = o.roads; futureRoads[e] = o.player
                    let length = LongestRoadCalculator.length(player: o.player, board: o.board, roads: futureRoads, buildings: o.buildings)
                    let rivalLength = o.roadLengths.enumerated().filter { $0.offset != o.player }.map(\.element).max() ?? 0
                    if o.longestRoadHolder != o.player && length >= 5 && length > rivalLength {
                        score = o.ownScore >= 8 ? 10_000 : 125
                    } else if length > o.roadLengths[o.player] && length >= max(3, rivalLength - 1) { score += 8 }
                }
            case .buyCard: score = o.ownScore >= 8 ? 80 : 25 + Double(o.knights[o.player]) * 3
            case .roll: score = 10
            case .endTurn: score = 0
            case .finishRoads: score = -5
            case .play(let card):
                switch card {
                case .knight: score = 40 + (o.board.hexes[o.robber].vertices.contains { o.buildings[$0]?.owner == o.player } ? 40 : 0)
                case .roadBuilding: score = 45
                case .plenty: score = 60
                case .monopoly: score = o.handSizes.enumerated().filter { $0.offset != o.player }.reduce(0) { $0 + Double($1.element) } > 8 ? 55 : -1
                case .victoryPoint: break
                }
            case .moveRobber(let h):
                score = 0
                for v in o.board.hexes[h].vertices {
                    if let b = o.buildings[v] {
                        let weight = Double(o.board.hexes[h].pips * (b.city ? 2 : 1))
                        score += b.owner == o.player ? -weight * 3 : weight * (1 + Double(o.scores[b.owner]) / 5)
                    }
                }
                if difficulty == .easy { score = Double(random.index(15)) }
            case .steal(let p): score = Double(o.scores[p] * 2 + min(6, o.handSizes[p]))
            case .monopoly(let r):
                // Estimate from public production; never inspect actual opponent resource identities.
                score = value(r) * o.buildings.reduce(0.0) { sum, pair in
                    guard pair.value.owner != o.player else { return sum }
                    return sum + o.board.vertices[pair.key].hexes.filter { o.board.hexes[$0].resource == r }.reduce(0.0) { $0 + Double(o.board.hexes[$1].pips) }
                }
            case .plenty(let cards): score = Resource.allCases.reduce(0.0) { $0 + Double(min(cards[$1], max(0, target[$1] - o.hand[$1]))) * 10 + Double(cards[$1]) * value($1) }
            case .bank(let give, let take):
                let ratio = o.ratios[give.rawValue]
                let before = deficit(o.hand, target)
                let after = o.hand - .one(give, ratio) + .one(take)
                score = after[give] >= target[give] && deficit(after, target) < before ? 18 + value(take) : -20
            default: break
            }
            if difficulty == .hard && o.phase == .actions {
                score += economicLookahead(action, o, production: production)
            }
            if difficulty == .easy { score += Double(random.index(18)) - 9 }
            ranked.append((action, score))
        }
        let best = ranked.max { $0.1 < $1.1 }!
        // Negotiate only to complete a concrete plan, after exhausting useful direct actions.
        let canBuild = o.legal.contains { action in
            switch action { case .road, .settlement, .city, .buyCard: return true; default: return false }
        }
        let cooldown = difficulty == .easy ? o.scores.count * 2 : o.scores.count
        let recentlyOffered = o.recentOffers.contains { $0.proposer == o.player && o.turn - $0.turn < cooldown }
        if o.phase == .actions && o.offersThisTurn == 0 && !canBuild && !recentlyOffered && best.1 < 18 {
            let need = Resource.allCases.filter { o.hand[$0] < target[$0] }.max { value($0) < value($1) }
            let extra = Resource.allCases.filter { o.hand[$0] > target[$0] }.min { value($0) < value($1) }
            if let need, let extra, need != extra {
                let after = o.hand - .one(extra) + .one(need)
                let completesPlan = after.contains(target)
                let efficientBank = o.legal.contains(.bank(give: extra, take: need))
                let worthWaiting = production[need.rawValue] >= (difficulty == .hard ? 0.20 : 0.28) && o.ownScore < 9
                let valueRatio = value(need) / value(extra)
                if completesPlan && !efficientBank && !worthWaiting && valueRatio >= (difficulty == .hard ? 1.4 : 1.15) {
                    let candidates = o.scores.indices.filter { rival in
                        rival != o.player && o.handSizes[rival] > 0 && o.scores[rival] < 8
                        && !o.recentOffers.contains { $0.proposer == o.player && $0.responder == rival
                            && $0.give == .one(extra) && $0.take == .one(need) && o.turn - $0.turn <= o.scores.count * 3 }
                    }
                    if let rival = candidates.min(by: { o.scores[$0] == o.scores[$1] ? $0 < $1 : o.scores[$0] < o.scores[$1] }) {
                        return .offer(to: rival, give: .one(extra), take: .one(need))
                    }
                }
            }
        }
        return best.0
    }
    static func deficit(_ hand: Resources, _ target: Resources) -> Int { Resource.allCases.reduce(0) { $0 + max(0, target[$1] - hand[$1]) } }
    static func expectedProduction(_ o: AIObservation) -> [Double] {
        var values = Array(repeating: 0.0, count: 5)
        // Dictionary iteration is randomized per process; floating-point addition order must not be.
        for v in o.buildings.keys.sorted() {
            guard let b = o.buildings[v], b.owner == o.player else { continue }
            for h in o.board.vertices[v].hexes { if let r = o.board.hexes[h].resource {
                values[r.rawValue] += Double(o.board.hexes[h].pips * (b.city ? 2 : 1)) / 36
            } }
        }
        return values
    }
    static func siteValue(_ v: Int, _ o: AIObservation, difficulty: Difficulty, production: [Double]) -> Double {
        var result = 0.0, types: Set<Resource> = []
        for h in o.board.vertices[v].hexes {
            let tile = o.board.hexes[h]
            guard let r = tile.resource else { continue }
            types.insert(r)
            let scarcity = difficulty == .easy ? 1 : 1 + 1 / (1 + production[r.rawValue] * 18)
            result += Double(tile.pips) * scarcity * 2
            if difficulty == .hard && (r == .grain || r == .ore) { result += Double(tile.pips) * 0.4 }
        }
        if difficulty != .easy { result += Double(types.count) * 4 }
        if difficulty == .hard {
            for port in o.board.ports where [o.board.edges[port.edge].a, o.board.edges[port.edge].b].contains(v) {
                result += port.resource.map { production[$0.rawValue] * 25 } ?? 5
            }
        }
        return result
    }
    static func openSite(_ v: Int, _ o: AIObservation) -> Bool {
        o.buildings[v] == nil && o.board.vertices[v].edges.allSatisfy { o.buildings[o.board.edges[$0].other(v)] == nil }
    }
    /// Bounded breadth-first route planning; opponent buildings stop traversal.
    static func routeValue(_ e: Int, _ o: AIObservation, difficulty: Difficulty, production: [Double]) -> Double {
        let edge = o.board.edges[e]
        var queue = [(edge.a, 0), (edge.b, 0)], visited: Set<Int> = [edge.a, edge.b], index = 0
        var best = -8.0
        while index < queue.count {
            let (v, distance) = queue[index]; index += 1
            if openSite(v, o) {
                let alreadyConnected = o.board.vertices[v].edges.contains { o.roads[$0] == o.player }
                if !alreadyConnected { best = max(best, siteValue(v, o, difficulty: difficulty, production: production) / Double(distance + 2) - Double(distance) * 4) }
            }
            guard distance < (difficulty == .hard ? 4 : 2), o.buildings[v] == nil || o.buildings[v]?.owner == o.player else { continue }
            for next in o.board.vertices[v].edges where next != e && o.roads[next] == nil {
                let n = o.board.edges[next].other(v)
                if visited.insert(n).inserted { queue.append((n, distance + 1)) }
            }
        }
        if o.buildings.values.filter({ $0.owner == o.player && !$0.city }).count >= 5 { best -= 30 }
        return best
    }
    static func plannedCost(_ o: AIObservation, difficulty: Difficulty) -> Resources {
        let settlements = o.buildings.values.filter { $0.owner == o.player && !$0.city }.count
        let cities = o.buildings.values.filter { $0.owner == o.player && $0.city }.count
        let canExpand = o.board.vertices.indices.contains { openSite($0, o) && o.board.vertices[$0].edges.contains { o.roads[$0] == o.player } }
        if canExpand && settlements < 5 { return .settlement }
        if settlements > 0 && cities < 4 && (o.hand[.ore] >= 2 || settlements >= 4 || difficulty == .hard && expectedProduction(o)[4] > 0.15) { return .city }
        if settlements < 5 && o.roads.values.filter({ $0 == o.player }).count < 15 {
            let available = o.board.edges.indices.contains { e in
                guard o.roads[e] == nil else { return false }
                return [o.board.edges[e].a, o.board.edges[e].b].contains { v in
                    if let b = o.buildings[v] { return b.owner == o.player }
                    return o.board.vertices[v].edges.contains { o.roads[$0] == o.player }
                }
            }
            if available { return .road }
        }
        if settlements > 0 && cities < 4 { return .city }
        return .development
    }
    /// Two-build economic horizon: rank remaining hands by time to the next useful purchase.
    /// Uses expected production and own hand only; no sampled private opponent states.
    static func economicLookahead(_ action: GameAction, _ o: AIObservation, production: [Double]) -> Double {
        var after = o.hand, future = production
        switch action {
        case .road: after = after - .road
        case .settlement(let v), .city(let v):
            if case .city = action { after = after - .city } else { after = after - .settlement }
            for h in o.board.vertices[v].hexes { if let r = o.board.hexes[h].resource { future[r.rawValue] += Double(o.board.hexes[h].pips) / 36 } }
        case .buyCard: after = after - .development
        case .bank(let give, let take): after = after - .one(give, o.ratios[give.rawValue]) + .one(take)
        default: return 0
        }
        let costs: [Resources] = [.settlement, .city, .development]
        let turns = costs.map { cost in
            Resource.allCases.map { r in Double(max(0, cost[r] - after[r])) / max(0.04, future[r.rawValue]) }.max() ?? 0
        }.min() ?? 30
        return 12 / (1 + turns / 4) + (after.total > 7 ? -2 : 0)
    }
}

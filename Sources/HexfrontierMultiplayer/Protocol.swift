import Foundation
import HexfrontierCore

public struct NetworkError: Error, LocalizedError, Sendable {
    public let code: String
    public let message: String
    public init(_ code: String, _ message: String) { self.code = code; self.message = message }
    public var errorDescription: String? { message }
}
public struct ActionDTO: Codable, Equatable, Sendable {
    public var type: String
    public var index: Int?
    public var resource: Int?
    public var otherResource: Int?
    public var card: String?
    public var accept: Bool?
    public var give: [Int]?
    public var take: [Int]?
    public var tradeID: Int?
    public init(type: String, index: Int? = nil, resource: Int? = nil, otherResource: Int? = nil,
                card: String? = nil, accept: Bool? = nil, give: [Int]? = nil, take: [Int]? = nil, tradeID: Int? = nil) {
        self.type = type; self.index = index; self.resource = resource; self.otherResource = otherResource
        self.card = card; self.accept = accept; self.give = give; self.take = take; self.tradeID = tradeID
    }
    public func action() throws -> GameAction {
        func number(_ value: Int?) throws -> Int {
            guard let value, (0...1000).contains(value) else { throw NetworkError("input", "Invalid selection.") }; return value
        }
        func res(_ value: Int?) throws -> Resource {
            guard let value, let r = Resource(rawValue: value) else { throw NetworkError("input", "Invalid resource.") }; return r
        }
        func bundle(_ value: [Int]?) throws -> Resources {
            guard let value, value.count == 5, value.allSatisfy({ (0...1_000_000).contains($0) }) else { throw NetworkError("input", "Supply five nonnegative resource amounts.") }
            return Resources(value[0], value[1], value[2], value[3], value[4])
        }
        switch type {
        case "settlement": return .settlement(try number(index))
        case "road": return .road(try number(index))
        case "city": return .city(try number(index))
        case "roll": return .roll
        case "endTurn": return .endTurn
        case "buyCard": return .buyCard
        case "discard": return .discard(try bundle(give))
        case "moveRobber": return .moveRobber(try number(index))
        case "steal": return .steal(try number(index))
        case "play": guard let card, let kind = DevelopmentCard(rawValue: card) else { throw NetworkError("input", "Invalid card.") }; return .play(kind)
        case "monopoly": return .monopoly(try res(resource))
        case "plenty": return .plenty(try bundle(take))
        case "finishRoads": return .finishRoads
        case "bank": return .bank(give: try res(resource), take: try res(otherResource))
        case "offer": return .offer(to: try number(index), give: try bundle(give), take: try bundle(take))
        case "offerAll": return .offerAll(give: try bundle(give), take: try bundle(take))
        case "respond": guard let accept else { throw NetworkError("input", "Choose Accept or Decline.") }; return .respond(accept: accept)
        case "counter": return .counter(give: try bundle(give), take: try bundle(take))
        case "chooseTrade": return .chooseTrade(player: try number(index))
        case "cancelTrade": return .cancelTrade
        default: throw NetworkError("input", "Unknown game action.")
        }
    }
    public init(_ action: GameAction) {
        self.init(type: "")
        switch action {
        case .settlement(let n): type = "settlement"; index = n
        case .road(let n): type = "road"; index = n
        case .city(let n): type = "city"; index = n
        case .roll: type = "roll"
        case .endTurn: type = "endTurn"
        case .buyCard: type = "buyCard"
        case .discard(let r): type = "discard"; give = r.array
        case .moveRobber(let n): type = "moveRobber"; index = n
        case .steal(let n): type = "steal"; index = n
        case .play(let c): type = "play"; card = c.rawValue
        case .monopoly(let r): type = "monopoly"; resource = r.rawValue
        case .plenty(let r): type = "plenty"; take = r.array
        case .finishRoads: type = "finishRoads"
        case .bank(let a, let b): type = "bank"; resource = a.rawValue; otherResource = b.rawValue
        case .offer(let n, let a, let b): type = "offer"; index = n; give = a.array; take = b.array
        case .respond(let a): type = "respond"; accept = a
        case .offerAll(let a, let b): type = "offerAll"; give = a.array; take = b.array
        case .chooseTrade(let n): type = "chooseTrade"; index = n
        case .cancelTrade: type = "cancelTrade"
        case .counter(let a, let b): type = "counter"; give = a.array; take = b.array
        }
    }
}
public extension Resources { var array: [Int] { Resource.allCases.map { self[$0] } } }
public struct ClientMessage: Codable, Sendable {
    public var version: Int = 1
    public var room: String
    public var id: String
    public var sequence: Int
    public var operation: String
    public var action: ActionDTO?
    public var seat: Int?
    public var difficulty: Difficulty?
    public var ready: Bool?
    public var color: Int?
    public var mode: BoardMode?
    public init(room: String, id: String = UUID().uuidString, sequence: Int, operation: String, action: ActionDTO? = nil) {
        self.room = room; self.id = id; self.sequence = sequence; self.operation = operation; self.action = action
    }
}
public struct CardView: Codable, Sendable { public var kind: DevelopmentCard; public var name: String; public var description: String; public var playable: Bool; public var boughtThisTurn: Bool }
public struct PlayerView: Codable, Sendable { public var name: String; public var score: Int; public var resourceCount: Int; public var cardCount: Int; public var knights: Int }
public struct GameView: Codable, Sendable {
    public var board: Board
    public var buildings: [Int: Building]
    public var roads: [Int: Int]
    public var players: [PlayerView]
    public var hand: [Int]
    public var cards: [CardView]
    public var legal: [ActionDTO]
    public var phase: Phase
    public var phaseLabel: String
    public var active: Int
    public var decisionPlayer: Int
    public var turn: Int
    public var revision: Int
    public var dice: [Int]
    public var robber: Int
    public var winner: Int?
    public var discardCount: Int
    public var trade: TradeOffer?
    public var broadcast: BroadcastTrade?
    public var history: [GameEvent]
    public var longestRoad: Int?
    public var largestArmy: Int?
    public var ratios: [Int]
    public init(_ state: GameState, viewer: Int) {
        board = state.board; buildings = state.buildings; roads = state.roads
        players = state.players.indices.map { p in PlayerView(name: state.players[p].name,
            score: state.score(p, hidden: p == viewer || state.winner != nil), resourceCount: state.players[p].resources.total,
            cardCount: state.players[p].cards.count, knights: state.players[p].knights) }
        hand = state.players[viewer].resources.array
        cards = state.players[viewer].cards.map { CardView(kind: $0.kind, name: $0.kind.name, description: $0.kind.explanation,
            playable: state.playableCards(viewer).contains($0.kind), boughtThisTurn: $0.boughtOnTurn >= state.turn) }
        legal = state.legalActions(for: viewer).map(ActionDTO.init)
        phase = state.phase; phaseLabel = state.phase.label; active = state.active; decisionPlayer = state.decisionPlayer
        turn = state.turn; revision = state.revision; dice = state.dice; robber = state.robber; winner = state.winner
        discardCount = state.discards[viewer] ?? 0; trade = state.trade; broadcast = state.broadcastTrade
        // Whitelist public events. Production is public, but never serialize arbitrary private fields.
        history = Array(state.history.suffix(80)).map { event in
            var safe = GameEvent(event.kind, event.player, event.message, location: event.location, otherPlayer: event.otherPlayer)
            safe.id = event.id; safe.dice = event.dice
            if event.player == viewer { safe.resources = event.resources }
            return safe
        }
        longestRoad = state.longestRoad; largestArmy = state.largestArmy
        ratios = Resource.allCases.map { state.ratio(viewer, resource: $0) }
    }
}

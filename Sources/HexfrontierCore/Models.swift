import Foundation

public enum Resource: Int, Codable, CaseIterable, Sendable {
    case lumber, brick, wool, grain, ore
    public var name: String { ["Wood", "Brick", "Wool", "Wheat", "Ore"][rawValue] }
    public var assetName: String { "resource-" + ["wood", "brick", "wool", "wheat", "ore"][rawValue] }
}

public struct Resources: Codable, Equatable, Hashable, Sendable {
    private var values: [Int]
    public init(_ lumber: Int = 0, _ brick: Int = 0, _ wool: Int = 0, _ grain: Int = 0, _ ore: Int = 0) {
        values = [lumber, brick, wool, grain, ore]
    }
    public subscript(_ resource: Resource) -> Int {
        get { values[resource.rawValue] }
        set { values[resource.rawValue] = newValue }
    }
    public var total: Int { values.reduce(0) { sum, value in
        let result = sum.addingReportingOverflow(value); return result.overflow ? Int.max : result.partialValue
    } }
    public var isValid: Bool { values.count == 5 && values.allSatisfy { $0 >= 0 } && total < Int.max }
    public func contains(_ other: Self) -> Bool { Resource.allCases.allSatisfy { self[$0] >= other[$0] } }
    public func missing(from available: Self) -> Self {
        var result = Self()
        for r in Resource.allCases { result[r] = max(0, self[r] - available[r]) }
        return result
    }
    public static func + (lhs: Self, rhs: Self) -> Self {
        var result = lhs; for r in Resource.allCases { let sum = lhs[r].addingReportingOverflow(rhs[r]); result[r] = sum.overflow ? -1 : sum.partialValue }; return result
    }
    public static func - (lhs: Self, rhs: Self) -> Self {
        var result = lhs; for r in Resource.allCases { let difference = lhs[r].subtractingReportingOverflow(rhs[r]); result[r] = difference.overflow ? -1 : difference.partialValue }; return result
    }
    public static func one(_ r: Resource, _ count: Int = 1) -> Self { var value = Self(); value[r] = count; return value }
    public static let road = Self(1, 1)
    public static let settlement = Self(1, 1, 1, 1)
    public static let city = Self(0, 0, 0, 2, 3)
    public static let development = Self(0, 0, 1, 1, 1)
    public var description: String { Resource.allCases.filter { self[$0] > 0 }.map { "\(self[$0]) \($0.name)" }.joined(separator: ", ") }
}

/// SplitMix64, including rejection sampling so bounded random draws have no modulo bias.
public struct SeededRandom: RandomNumberGenerator, Codable, Equatable, Sendable {
    public var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
    public mutating func index(_ upper: Int) -> Int {
        precondition(upper > 0)
        let bound = UInt64(upper), threshold = (0 &- bound) % bound
        var value = next()
        while value < threshold { value = next() }
        return Int(value % bound)
    }
    public mutating func shuffle<T>(_ values: inout [T]) {
        guard values.count > 1 else { return }
        for i in stride(from: values.count - 1, through: 1, by: -1) { values.swapAt(i, index(i + 1)) }
    }
}

public enum Difficulty: String, Codable, CaseIterable, Sendable { case easy, medium, hard }
public enum DevelopmentCard: String, Codable, CaseIterable, Sendable {
    case knight, victoryPoint, roadBuilding, monopoly, plenty
    public var name: String {
        switch self { case .knight: return "Knight"; case .victoryPoint: return "Victory Point"
        case .roadBuilding: return "Road Building"; case .monopoly: return "Monopoly"; case .plenty: return "Year of Plenty" }
    }
}
public extension DevelopmentCard {
    var explanation: String {
        switch self {
        case .knight: return "Move the robber to another hex and steal one random resource from an eligible opponent. Played Knights count toward Largest Army."
        case .victoryPoint: return "Worth 1 hidden victory point. Counts toward winning the game, even on the turn you purchase it."
        case .roadBuilding: return "Build up to 2 roads for free, following normal placement rules."
        case .monopoly: return "Choose one resource. Every opponent gives you all the cards they have of that resource."
        case .plenty: return "Choose 2 resources to receive from the unlimited bank. You may choose the same resource twice."
        }
    }
}
public struct HeldCard: Codable, Equatable, Sendable {
    public var kind: DevelopmentCard
    public var boughtOnTurn: Int
    public init(_ kind: DevelopmentCard, turn: Int) { self.kind = kind; boughtOnTurn = turn }
}
public struct Player: Codable, Equatable, Sendable {
    public var name: String
    public var difficulty: Difficulty?
    public var resources = Resources()
    public var cards: [HeldCard] = []
    public var knights = 0
    public init(name: String, difficulty: Difficulty? = nil) { self.name = name; self.difficulty = difficulty }
}
public struct Building: Codable, Equatable, Sendable {
    public var owner: Int
    public var city: Bool
    public init(owner: Int, city: Bool = false) { self.owner = owner; self.city = city }
}
public enum Phase: String, Codable, Sendable {
    case setupSettlement, setupRoad, preRoll, discard, robber, steal, actions, freeRoads, monopoly, plenty, trade, gameOver
    public var label: String {
        switch self {
        case .setupSettlement: return "Choose a starting settlement"
        case .setupRoad: return "Connect your starting road"
        case .preRoll: return "Roll the dice"
        case .discard: return "Return half your hand"
        case .robber: return "Move the robber"
        case .steal: return "Choose an opponent"
        case .actions: return "Trade, build, and explore"
        case .freeRoads: return "Build free roads"
        case .monopoly: return "Choose a resource to collect"
        case .plenty: return "Choose resources from the bank"
        case .trade: return "Trade offer awaiting a response"
        case .gameOver: return "The frontier has a new champion"
        }
    }
}
public struct TradeOffer: Codable, Equatable, Sendable {
    public var id: Int?
    public var proposer: Int
    public var responder: Int
    public var give: Resources
    public var take: Resources
    public var counters: Int = 0
    public init(proposer: Int, responder: Int, give: Resources, take: Resources, counters: Int = 0, id: Int? = nil) {
        self.id = id; self.proposer = proposer; self.responder = responder; self.give = give; self.take = take; self.counters = counters
    }
}
public extension TradeOffer {
    /// Compare participant-directed bundles, ignoring presentation and negotiation metadata.
    func isEconomicallyEquivalent(to other: TradeOffer) -> Bool {
        guard proposer != responder, other.proposer != other.responder else { return false }
        if proposer == other.proposer && responder == other.responder {
            return give == other.give && take == other.take
        }
        return proposer == other.responder && responder == other.proposer
            && give == other.take && take == other.give
    }
}
/// One proposal, collected in seat order. No exchange occurs until the proposer chooses.
public struct BroadcastTrade: Codable, Equatable, Sendable {
    public var id: Int?
    public enum Reply: String, Codable, Sendable { case accepted, declined, countered }
    public struct Response: Codable, Equatable, Sendable {
        public var player: Int
        public var reply: Reply
        public var offer: TradeOffer
    }
    public var proposer: Int
    public var give: Resources
    public var take: Resources
    public var recipients: [Int]
    public var responses: [Response] = []
    public var complete: Bool { responses.count == recipients.count }
}
public enum GameAction: Equatable, Sendable {
    case settlement(Int), road(Int), city(Int), roll, endTurn, buyCard
    case discard(Resources), moveRobber(Int), steal(Int)
    case play(DevelopmentCard), monopoly(Resource), plenty(Resources), finishRoads
    case bank(give: Resource, take: Resource)
    case offer(to: Int, give: Resources, take: Resources), respond(accept: Bool)
    case offerAll(give: Resources, take: Resources), chooseTrade(player: Int), cancelTrade
    case counter(give: Resources, take: Resources)
}
public struct GameEvent: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case setup, dice, production, build, robber, theft, discard, card, trade, award, turn, victory }
    public var kind: Kind
    public var player: Int
    public var message: String
    public var id: String?
    public var resources: Resources?
    public var dice: [Int]?
    public var location: Int?
    public var otherPlayer: Int?
    public init(_ kind: Kind, _ player: Int, _ message: String, location: Int? = nil, otherPlayer: Int? = nil) {
        self.kind = kind; self.player = player; self.message = message; self.location = location; self.otherPlayer = otherPlayer
    }
}
public struct RuleError: Error, LocalizedError, Equatable {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// The bank has no inventory: sources create cards, sinks retire them.
public enum BankSupply: String, Sendable { case unlimited }
public struct TradeAttempt: Codable, Equatable, Sendable {
    public var proposer: Int
    public var responder: Int
    public var give: Resources
    public var take: Resources
    public var turn: Int
}

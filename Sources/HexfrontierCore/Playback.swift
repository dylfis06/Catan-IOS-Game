import Foundation

/// Presentation-only timing. Never an input to the rules engine or AI.
public enum PlaybackSpeed: Int, Codable, CaseIterable, Sendable {
    case slow, normal, fast, instant
    public var label: String { ["Slow", "Normal", "Fast", "Instant"][rawValue] }
    public var multiplier: Double { [6, 3, 1, 0][rawValue] }
    public var actionPause: Double { 0.45 * multiplier }
    public var diceDuration: Double { 0.45 * multiplier }
    public var highlightDuration: Double { 0.85 * multiplier }
    public var resourceDuration: Double { 0.45 * multiplier }
    public var buildingDuration: Double { 0.4 * multiplier }
    public var robberDuration: Double { 0.4 * multiplier }
    public func duration(for kind: GameEvent.Kind) -> Double {
        kind == .dice ? diceDuration + highlightDuration : max(actionPause, buildingDuration)
    }
}

/// One committed command, with public events and only the viewing player's hand delta.
public struct PresentationBatch: Equatable, Sendable {
    public var id: String
    public var events: [GameEvent]
    public var ownDelta: Resources
    public init(before: GameState, after: GameState, events: [GameEvent], viewer: Int) {
        id = "\(after.seed):\(after.revision)"
        self.events = events
        ownDelta = after.players[viewer].resources - before.players[viewer].resources
    }
}

/// Deduplicates delivery without altering authoritative state or executing commands.
public struct PresentationQueue: Sendable {
    private var seen: Set<String> = []
    private var pending: [PresentationBatch] = []
    public init() {}
    public var isEmpty: Bool { pending.isEmpty }
    public mutating func enqueue(_ batch: PresentationBatch) {
        guard seen.insert(batch.id).inserted else { return }
        pending.append(batch)
    }
    public mutating func next() -> PresentationBatch? {
        pending.isEmpty ? nil : pending.removeFirst()
    }
}

public struct TradePerspective: Equatable, Sendable {
    public let give: Resources
    public let receive: Resources
    public init(offer: TradeOffer, viewer: Int) {
        give = viewer == offer.proposer ? offer.give : offer.take
        receive = viewer == offer.proposer ? offer.take : offer.give
    }
}

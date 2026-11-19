import Foundation

public enum PlacementKind: String, CaseIterable, Sendable {
    case settlement, road, city, robber
}

public enum PlacementTarget: Hashable, Sendable {
    case settlement(Int), road(Int), city(Int), robber(Int)
    public init?(action: GameAction) {
        switch action {
        case .settlement(let i): self = .settlement(i)
        case .road(let i): self = .road(i)
        case .city(let i): self = .city(i)
        case .moveRobber(let i): self = .robber(i)
        default: return nil
        }
    }
    public var kind: PlacementKind {
        switch self { case .settlement: return .settlement; case .road: return .road; case .city: return .city; case .robber: return .robber }
    }
    public var action: GameAction {
        switch self { case .settlement(let i): return .settlement(i); case .road(let i): return .road(i); case .city(let i): return .city(i); case .robber(let i): return .moveRobber(i) }
    }
}

/// Presentation only: the caller supplies the engine's legal actions, never invented positions.
public struct PlacementPreview: Equatable, Sendable {
    public static let minimumOpacity = 0.35
    public static let maximumOpacity = 0.85
    public static let cycleDuration = 1.0
    public let targets: [PlacementTarget]
    public let selected: PlacementTarget?
    public init(legal: [GameAction], kind: PlacementKind?, selected: GameAction?) {
        let targets = legal.compactMap(PlacementTarget.init).filter { $0.kind == kind }
        self.targets = targets
        let candidate = selected.flatMap(PlacementTarget.init)
        self.selected = candidate.flatMap { targets.contains($0) ? $0 : nil }
    }
    public func opacity(for target: PlacementTarget) -> Double {
        target == selected ? 1 : Self.maximumOpacity
    }
    public func pulses(_ target: PlacementTarget, reduceMotion: Bool) -> Bool {
        targets.contains(target) && target != selected && !reduceMotion
    }
}

/// A read-only quantity equation. Negative projections explain unaffordable incoming offers.
public struct InventoryProjection: Equatable, Sendable {
    public let current: Int
    public let give: Int
    public let receive: Int
    public let result: Int?
    public var affordable: Bool { current >= 0 && give >= 0 && receive >= 0 && give <= current && result != nil }
    public init(current: Int, give: Int = 0, receive: Int = 0) {
        self.current = current; self.give = give; self.receive = receive
        let remaining = current.subtractingReportingOverflow(give)
        let total = remaining.partialValue.addingReportingOverflow(receive)
        result = remaining.overflow || total.overflow ? nil : total.partialValue
    }
    public var equation: String {
        guard give != 0 || receive != 0 else { return String(current) }
        return "\(current)" + (give == 0 ? "" : " − \(give)") + (receive == 0 ? "" : " + \(receive)") + " = \(result.map(String.init) ?? "—")"
    }
    /// Editor bounds use the live personal hand; a stale draft can always be reduced.
    public static func adjusted(_ quantity: Int, increment: Bool, limit: Int?) -> Int {
        let value = max(0, quantity)
        if !increment { return max(0, value - 1) }
        guard value < (limit.map { max(0, $0) } ?? (Int.max - 1)) else { return value }
        return value + 1
    }
}

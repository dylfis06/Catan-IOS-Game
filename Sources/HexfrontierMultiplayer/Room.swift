import Foundation
import HexfrontierCore

public struct Seat: Codable, Sendable {
    public var id = UUID().uuidString
    public var name: String = ""
    public var color: Int
    public var difficulty: Difficulty?
    public var credentialHash: String?
    public var expires: Date?
    public var ready = false
    public init(color: Int) { self.color = color }
    public var empty: Bool { credentialHash == nil && difficulty == nil }
}
public struct Receipt: Codable, Sendable { public var seatID: String; public var sequence: Int }
public struct RoomDocument: Codable, Sendable {
    public var format = 1
    public var id = UUID().uuidString
    public var code: String
    public var sequence = 0
    public var seats: [Seat]
    public var hostID: String
    public var mode: BoardMode = .balanced
    public var game: SaveData?
    public var receipts: [String: Receipt] = [:]
    public var expires: Date
    public var abandoned = false
    public init(code: String, name: String, hash: String, count: Int, now: Date = Date()) throws {
        guard (3...4).contains(count), code.count == 6 else { throw NetworkError("input", "Choose three or four seats.") }
        self.code = code; seats = (0..<count).map { Seat(color: $0) }; hostID = seats[0].id
        seats[0].name = try Self.displayName(name); seats[0].credentialHash = hash
        seats[0].expires = now.addingTimeInterval(30 * 86400); expires = now.addingTimeInterval(30 * 86400)
    }
    /// Less common given names for bot seats. Bots never share a name with each other or with a human seat.
    public static let botNames = ["Ansel", "Beatrix", "Cosima", "Desmond", "Elowen", "Fenwick", "Ottoline", "Hollis",
        "Isolde", "Jessamy", "Leopold", "Marisol", "Niamh", "Oberon", "Perpetua", "Quentin", "Rosalind", "Thaddeus",
        "Ulrica", "Valentin", "Wilhelmina", "Xanthe", "Ysolde", "Zebulon", "Aurelio", "Clementine", "Evander",
        "Ignatius", "Linnea", "Marigold", "Peregrine", "Saoirse", "Tamsin", "Wendeline", "Bertram", "Odessa"]
    /// Gives every bot seat a unique name: keeps a bot's current name when it is still unique, otherwise picks a
    /// random unused one. Comparison ignores case so "Hollis" and "hollis" count as the same name.
    mutating func assignBotNames<R: RandomNumberGenerator>(using rng: inout R) {
        var taken = Set(seats.filter { $0.difficulty == nil && !$0.name.isEmpty }.map { $0.name.lowercased() })
        for i in seats.indices where seats[i].difficulty != nil {
            let current = seats[i].name.lowercased()
            if Self.botNames.contains(seats[i].name), !taken.contains(current) { taken.insert(current); continue }
            let available = Self.botNames.filter { !taken.contains($0.lowercased()) }
            let pick = available.randomElement(using: &rng) ?? "Bot \(i + 1)"
            seats[i].name = pick; taken.insert(pick.lowercased())
        }
    }
    mutating func assignBotNames() { var rng = SystemRandomNumberGenerator(); assignBotNames(using: &rng) }
    public static func displayName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...24).contains(trimmed.count), trimmed.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " _-'")).contains($0) }) else {
            throw NetworkError("input", "Use 1–24 letters, numbers, spaces, apostrophes, underscores or hyphens.")
        }
        return trimmed
    }
    public func participant(_ hash: String, now: Date = Date()) throws -> Int {
        guard expires > now, !abandoned,
              let seat = seats.firstIndex(where: { $0.credentialHash == hash && ($0.expires ?? .distantPast) > now }) else {
            throw NetworkError("unauthorized", "This seat session is unavailable or expired.")
        }
        return seat
    }
    public func validated() throws {
        guard format == 1, (3...4).contains(seats.count), Set(seats.map(\.id)).count == seats.count,
              seats.contains(where: { $0.id == hostID }), Set(seats.map(\.color)).count == seats.count else {
            throw NetworkError("storage", "Invalid persisted room.")
        }
        if let game { _ = try SaveData.decode(game.encoded()) }
    }
}
public struct SeatView: Codable, Sendable {
    public var id: String; public var name: String; public var color: Int; public var difficulty: Difficulty?
    public var ready: Bool; public var empty: Bool; public var connected: Bool
}
public struct Snapshot: Codable, Sendable {
    public var version = 1
    public var type = "snapshot"
    public var room: String
    public var matchID: String
    public var sequence: Int
    public var eventSequence: Int
    public var viewer: Int
    public var host: Int
    public var seats: [SeatView]
    public var mode: BoardMode
    public var game: GameView?
    public init(_ room: RoomDocument, viewer: Int, connected: Set<String>) {
        self.room = room.code; matchID = room.id; sequence = room.sequence; eventSequence = room.sequence
        self.viewer = viewer; host = room.seats.firstIndex { $0.id == room.hostID } ?? 0; mode = room.mode
        seats = room.seats.map { SeatView(id: $0.id, name: $0.name, color: $0.color, difficulty: $0.difficulty,
            ready: $0.ready, empty: $0.empty, connected: connected.contains($0.id)) }
        game = room.game.map { GameView($0.state, viewer: viewer) }
    }
}

public actor RoomSession {
    public typealias Persist = @Sendable (RoomDocument, Int) async throws -> Void
    private var document: RoomDocument
    private var writing = false
    private let persist: Persist
    public init(_ room: RoomDocument, persist: @escaping Persist) throws {
        try room.validated(); document = room; self.persist = persist
    }
    public func snapshot(hash: String, connected: Set<String> = []) throws -> Snapshot {
        Snapshot(document, viewer: try document.participant(hash), connected: connected)
    }
    public func join(name: String, hash: String) async throws -> Snapshot {
        guard !writing else { throw NetworkError("busy", "A change is saving. Retry.") }
        guard document.game == nil, document.expires > Date(), !document.abandoned,
              let seat = document.seats.firstIndex(where: \.empty) else { throw NetworkError("full", "This lobby is full or already started.") }
        var next = document
        next.seats[seat].name = try RoomDocument.displayName(name); next.seats[seat].credentialHash = hash
        next.seats[seat].expires = Date().addingTimeInterval(30 * 86400)
        next.assignBotNames()
        try await save(next)
        return try snapshot(hash: hash)
    }
    public func command(_ message: ClientMessage, hash: String, disconnected: Set<String> = []) async throws -> Snapshot? {
        let p = try document.participant(hash)
        guard message.version == 1, message.room == document.code, UUID(uuidString: message.id) != nil else { throw NetworkError("protocol", "Unsupported or invalid message.") }
        if let receipt = document.receipts[message.id] {
            guard receipt.seatID == document.seats[p].id else { throw NetworkError("unauthorized", "Action ID belongs to another participant.") }
            return try snapshot(hash: hash)
        }
        guard !writing else { throw NetworkError("busy", "A change is saving. Retry.") }
        guard message.sequence == document.sequence else { throw NetworkError("stale", "State changed. Sync before acting.") }
        guard document.receipts.count < 100_000 else { throw NetworkError("limit", "Match command limit reached.") }
        var next = document
        func host() throws { guard next.seats[p].id == next.hostID else { throw NetworkError("unauthorized", "Only the host can do that.") } }
        func lobby() throws { guard next.game == nil else { throw NetworkError("phase", "The match already started.") } }
        switch message.operation {
        case "ready": try lobby(); next.seats[p].ready = message.ready ?? false
        case "color":
            try lobby()
            guard let color = message.color, (0...3).contains(color), !next.seats.enumerated().contains(where: { $0.offset != p && !$0.element.empty && $0.element.color == color }) else { throw NetworkError("input", "Choose an available color.") }
            if let other = next.seats.indices.first(where: { $0 != p && next.seats[$0].color == color }) { next.seats[other].color = next.seats[p].color }
            next.seats[p].color = color; next.seats[p].ready = false
        case "bot":
            try host(); try lobby()
            guard let seat = message.seat, next.seats.indices.contains(seat), next.seats[seat].credentialHash == nil else { throw NetworkError("input", "Choose an empty or bot seat.") }
            next.seats[seat].difficulty = message.difficulty
            if message.difficulty == nil { next.seats[seat].name = "" }
            next.assignBotNames()
            next.seats[seat].ready = message.difficulty != nil
        case "settings": try host(); try lobby(); next.mode = message.mode ?? .balanced; for i in next.seats.indices where next.seats[i].difficulty == nil { next.seats[i].ready = false }
        case "start":
            try host(); try lobby()
            guard next.seats.allSatisfy({ !$0.empty && $0.ready }) else { throw NetworkError("ready", "Fill all seats and have every player mark Ready.") }
            next.game = SaveData(state: try GameState(players: next.seats.map { Player(name: $0.name, difficulty: $0.difficulty) }, seed: UInt64.random(in: 0...UInt64.max), mode: next.mode))
        case "leave":
            try lobby()
            let wasHost = next.seats[p].id == next.hostID
            next.seats[p] = Seat(color: next.seats[p].color)
            if wasHost {
                if let replacement = next.seats.first(where: { $0.credentialHash != nil }) { next.hostID = replacement.id }
                else { next.abandoned = true; next.hostID = next.seats[p].id }
            }
        case "abandon": try host(); next.abandoned = true
        case "replace":
            try host()
            guard var game = next.game, let seat = message.seat, next.seats.indices.contains(seat), seat != p,
                  let difficulty = message.difficulty, disconnected.contains(next.seats[seat].id), next.seats[seat].credentialHash != nil else { throw NetworkError("input", "Only a disconnected human can be explicitly replaced.") }
            next.seats[seat].credentialHash = nil; next.seats[seat].expires = nil; next.seats[seat].difficulty = difficulty
            game.state.players[seat].difficulty = difficulty; next.game = game
        case "action":
            guard let saved = next.game, let action = message.action else { throw NetworkError("phase", "No match action supplied.") }
            if ["respond", "counter", "chooseTrade", "cancelTrade"].contains(action.type) {
                guard action.tradeID != nil, action.tradeID == (saved.state.broadcastTrade?.id ?? saved.state.trade?.id) else { throw NetworkError("stale", "Trade is no longer current.") }
            }
            var engine = GameEngine(state: saved.state)
            try engine.apply(action.action(), by: p, commandID: message.id, expectedRevision: saved.state.revision, expectedTradeID: action.tradeID)
            next.game = SaveData(state: engine.state)
        default: throw NetworkError("protocol", "Unknown command.")
        }
        next.receipts[message.id] = Receipt(seatID: document.seats[p].id, sequence: document.sequence + 1)
        try await save(next)
        if message.operation == "leave" || message.operation == "abandon" { return nil }
        return try snapshot(hash: hash)
    }
    public func stepBot() async throws -> Bool {
        guard !writing, !document.abandoned, let saved = document.game, saved.state.winner == nil,
              let difficulty = saved.state.players[saved.state.decisionPlayer].difficulty else { return false }
        let state = saved.state, sequence = document.sequence
        let action = await Task.detached { AIPlayer.choose(AIObservation(state: state, player: state.decisionPlayer), difficulty: difficulty) }.value
        guard !writing, document.sequence == sequence else { return true }
        var engine = GameEngine(state: state)
        try engine.apply(action, by: state.decisionPlayer, commandID: UUID().uuidString, expectedRevision: state.revision)
        var next = document; next.game = SaveData(state: engine.state)
        try await save(next); return true
    }
    private func save(_ candidate: RoomDocument) async throws {
        writing = true; defer { writing = false }
        var next = candidate; next.sequence = document.sequence + 1
        try next.validated()
        try await persist(next, document.sequence)
        document = next
    }
}

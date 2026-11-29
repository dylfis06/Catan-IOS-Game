import Vapor
import Crypto
import HexfrontierMultiplayer

struct Failure: Codable { var version = 1; var type = "error"; var id: String?; var code: String; var message: String }
struct Peer: @unchecked Sendable { let socket: WebSocket; let hash: String; let seatID: String }
func fingerprint(_ token: String) -> String { SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined() }
func credential() -> String { (0..<32).map { _ in UInt8.random(in: 0...255) }.map { String(format: "%02x", $0) }.joined() }
actor Hub {
    let repository: Repository
    var rooms: [String: Task<RoomSession, Error>] = [:]
    var peers: [String: [UUID: Peer]] = [:]
    var pumping: Set<String> = []
    var repump: Set<String> = []
    var rates: [String: (Date, Int)] = [:]
    init(_ repository: Repository) { self.repository = repository }
    func limit(_ key: String, maximum: Int, seconds: Double = 60) throws {
        let now = Date()
        if rates.count > 20_000 { rates = rates.filter { now.timeIntervalSince($0.value.0) < 60 } }
        let old = rates[key] ?? (now, 0), count = now.timeIntervalSince(old.0) >= seconds ? 1 : old.1 + 1
        rates[key] = (now.timeIntervalSince(old.0) >= seconds ? now : old.0, count)
        guard count <= maximum else { throw Abort(.tooManyRequests) }
    }
    func room(_ code: String) async throws -> RoomSession {
        guard code.count == 6, code.allSatisfy({ "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".contains($0) }) else { throw Abort(.notFound) }
        if let existing = rooms[code] { return try await existing.value }
        if rooms.count >= 2000 {
            for key in Array(rooms.keys) where peers[key]?.isEmpty != false && !pumping.contains(key) { rooms.removeValue(forKey: key) }
        }
        guard rooms.count < 2000 else { throw Abort(.serviceUnavailable) }
        let repo = repository
        let task = Task { let document = try await repo.load(code); return try RoomSession(document) { try await repo.save($0, previous: $1) } }
        rooms[code] = task
        do { return try await task.value } catch { rooms.removeValue(forKey: code); throw error }
    }
    func create(name: String, count: Int, hash: String) async throws -> Snapshot {
        // A database uniqueness constraint handles the very unlikely code collision.
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        let code = String((0..<6).map { _ in alphabet.randomElement()! })
        let doc = try RoomDocument(code: code, name: name, hash: hash, count: count)
        try await repository.create(doc)
        return try await room(code).snapshot(hash: hash)
    }
    func snapshot(_ code: String, hash: String) async throws -> Snapshot {
        try await room(code).snapshot(hash: hash, connected: Set(peers[code, default: [:]].values.map(\.seatID)))
    }
    func command(_ message: ClientMessage, hash: String) async throws -> Snapshot? {
        try limit("action:" + hash, maximum: 60)
        let session = try await room(message.room)
        let current = try await snapshot(message.room, hash: hash)
        let absent = Set(current.seats.filter { !$0.connected }.map(\.id))
        let result = try await session.command(message, hash: hash, disconnected: absent)
        await publish(message.room); kick(message.room)
        return result
    }
    func attach(_ socket: WebSocket, code: String, hash: String) async throws {
        let view = try await snapshot(code, hash: hash)
        guard peers.values.reduce(0, { $0 + $1.count }) < 500,
              peers[code, default: [:]].count < 12,
              peers[code, default: [:]].values.filter({ $0.hash == hash }).count < 2 else { throw Abort(.tooManyRequests) }
        let id = UUID(); peers[code, default: [:]][id] = Peer(socket: socket, hash: hash, seatID: view.seats[view.viewer].id)
        socket.onClose.whenComplete { _ in Task { await self.detach(code, id: id) } }
        // WebSocketKit callback storage is event-loop bound, even when our caller is an actor.
        try await socket.eventLoop.submit {
        socket.pingInterval = .seconds(20)
        socket.onText { socket, text in
            Task {
                guard text.utf8.count <= 16_384 else { try? await socket.close(code: .messageTooLarge); return }
                do {
                    let message = try JSONDecoder().decode(ClientMessage.self, from: Data(text.utf8))
                    guard message.room == code else { throw NetworkError("unauthorized", "Wrong room.") }
                    guard message.version == 1, UUID(uuidString: message.id) != nil else {
                        throw NetworkError("protocol", "Use protocol version 1 and a UUID command ID.")
                    }
                    if message.operation == "sync" {
                        try await self.limit("sync:" + hash, maximum: 60)
                        try await socket.send(String(decoding: JSONEncoder().encode(try await self.snapshot(code, hash: hash)), as: UTF8.self))
                    } else {
                        _ = try await self.command(message, hash: hash)
                        try await socket.send("{\"version\":1,\"type\":\"ack\",\"id\":\"\(message.id)\"}")
                    }
                } catch { await self.failure(socket, error: error) }
            }
        }
        socket.onBinary { socket, _ in socket.close(promise: nil) }
        }.get()
        await publish(code); kick(code)
    }
    func failure(_ socket: WebSocket, error: Error) async {
        let known = error as? NetworkError
        let reason = known?.message ?? (error as? AbortError)?.reason ?? (error as? HexfrontierRuleError)?.localizedDescription ?? "The action could not be completed. Sync and try again."
        if let data = try? JSONEncoder().encode(Failure(code: known?.code ?? "rejected", message: reason)) { try? await socket.send(String(decoding: data, as: UTF8.self)) }
    }
    func detach(_ code: String, id: UUID) async { peers[code]?[id] = nil; await publish(code) }
    func publish(_ code: String) async {
        for peer in Array(peers[code, default: [:]].values) {
            do { let view = try await snapshot(code, hash: peer.hash); try await peer.socket.send(String(decoding: JSONEncoder().encode(view), as: UTF8.self)) }
            catch { try? await peer.socket.close() }
        }
    }
    func kick(_ code: String) {
        guard peers[code]?.isEmpty == false else { return }
        // A human commit can finish while an existing pump is yielding out of stepBot.
        // Remember that wake-up instead of leaving the next bot turn stalled.
        guard !pumping.contains(code) else { repump.insert(code); return }
        pumping.insert(code)
        Task { await self.pump(code) }
    }
    func pump(_ code: String) async {
        defer {
            pumping.remove(code)
            if repump.remove(code) != nil { kick(code) }
        }
        do {
            let session = try await room(code)
            var count = 0
            while peers[code]?.isEmpty == false, try await session.stepBot() {
                await publish(code); count += 1
                if count >= 1000 { break }
                try await Task.sleep(nanoseconds: 150_000_000)
            }
        } catch { for peer in peers[code, default: [:]].values { await failure(peer.socket, error: error) } }
    }
}
// Keep error messages limited to intentional rule rejections, never database diagnostics.
import HexfrontierCore
typealias HexfrontierRuleError = RuleError

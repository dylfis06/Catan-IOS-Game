import Vapor
import Fluent
import SQLKit
import HexfrontierMultiplayer

final class RoomRow: Model, @unchecked Sendable {
    static let schema = "rooms"
    @ID(custom: "code", generatedBy: .user) var id: String?
    @Field(key: "sequence") var sequence: Int
    @Field(key: "payload") var payload: Data
    @Field(key: "expires") var expires: Date
    init() {}
    init(_ room: RoomDocument) throws { id = room.code; sequence = room.sequence; payload = try JSONEncoder().encode(room); expires = room.expires }
}
struct CreateRooms: AsyncMigration {
    func prepare(on db: Database) async throws {
        try await db.schema("rooms").field("code", .string, .identifier(auto: false))
            .field("sequence", .int, .required).field("payload", .data, .required).field("expires", .datetime, .required).create()
    }
    func revert(on db: Database) async throws { try await db.schema("rooms").delete() }
}
struct Repository: Sendable {
    let db: Database
    func create(_ room: RoomDocument) async throws { try await RoomRow(room).create(on: db) }
    func load(_ code: String) async throws -> RoomDocument {
        guard let row = try await RoomRow.find(code, on: db), row.expires > Date() else { throw Abort(.notFound, reason: "Room is unavailable.") }
        let doc = try JSONDecoder().decode(RoomDocument.self, from: row.payload); try doc.validated(); return doc
    }
    func save(_ room: RoomDocument, previous: Int) async throws {
        let payload = try JSONEncoder().encode(room)
        try await db.transaction { transaction in
            guard let sql = transaction as? SQLDatabase else { throw Abort(.internalServerError) }
            let row = try await sql.raw("UPDATE rooms SET payload = \(bind: payload), sequence = \(bind: room.sequence) WHERE code = \(bind: room.code) AND sequence = \(bind: previous) RETURNING code").first()
            guard row != nil else { throw NetworkError("conflict", "Room changed on another server. Reconnect.") }
        }
    }
    func cleanup() async throws { try await RoomRow.query(on: db).filter(\.$expires < Date()).delete() }
}

import XCTVapor
@testable import App
import HexfrontierMultiplayer

final class APITests: XCTestCase {
    func testRealDatabaseCreateAndPrivateSnapshot() async throws {
        guard Environment.get("DATABASE_URL") != nil else { throw XCTSkip("PostgreSQL DATABASE_URL required") }
        let app = try await Application.make(.testing)
        try await configure(app)
        do {
            var cookie = "", code = ""
            try app.test(.POST, "api/lobbies", beforeRequest: { req in
                req.headers.add(name: .origin, value: Environment.get("PUBLIC_ORIGIN")!)
                try req.content.encode(CreateInput(name: "Test host", count: 3))
            }, afterResponse: { res in
                XCTAssertEqual(res.status, .ok)
                let snapshot = try res.content.decode(Snapshot.self)
                code = snapshot.room
                cookie = res.headers[.setCookie].first!.components(separatedBy: ";")[0]
                XCTAssertEqual(snapshot.viewer, 0); XCTAssertNil(snapshot.game)
                XCTAssertFalse(res.body.string.contains("credentialHash"))
            })
            try app.test(.GET, "api/rooms/\(code)", afterResponse: { XCTAssertEqual($0.status, .unauthorized) })
            try app.test(.GET, "api/rooms/\(code)", beforeRequest: { $0.headers.add(name: .cookie, value: cookie) }, afterResponse: { XCTAssertEqual($0.status, .ok) })
            try app.test(.POST, "api/lobbies", beforeRequest: { req in
                req.headers.add(name: .origin, value: "https://untrusted.invalid")
                try req.content.encode(CreateInput(name: "Other", count: 3))
            }, afterResponse: { XCTAssertEqual($0.status, .forbidden) })
            try await app.asyncShutdown()
        } catch { try? await app.asyncShutdown(); throw error }
    }
}

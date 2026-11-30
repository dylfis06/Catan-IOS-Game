import Vapor
import Fluent
import FluentPostgresDriver
import HexfrontierMultiplayer
import HexfrontierCore

extension ClientMessage: Content {}
struct SafeErrors: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: AsyncResponder) async throws -> Response {
        do { return try await next.respond(to: request) }
        catch {
            let network = error as? NetworkError
            let reason = network?.message ?? (error as? RuleError)?.message ?? (error as? AbortError)?.reason ?? "Request failed. Retry or reconnect."
            let result = try response(Failure(code: network?.code ?? "rejected", message: reason))
            result.status = (error as? AbortError)?.status ?? (network?.code == "unauthorized" ? .unauthorized :
                (network != nil || error is RuleError || error is DecodingError ? .badRequest : .internalServerError))
            return result
        }
    }
}

struct CreateInput: Content { var name: String; var count: Int }
struct JoinInput: Content { var name: String }
/// nginx overwrites X-Real-IP with the client address it resolved (see Deploy/nginx.conf.template),
/// and the server port is published on loopback only, so the header cannot be injected from outside.
func clientAddress(_ req: Request) -> String {
    if let real = req.headers.first(name: "X-Real-IP"), !real.isEmpty, real.count <= 64 { return real }
    return req.remoteAddress?.ipAddress ?? "proxy"
}
func cookieName(_ code: String) -> String { "hf_" + code }
func hash(_ req: Request, code: String) throws -> String {
    guard let token = req.cookies[cookieName(code)]?.string, token.count == 64 else { throw Abort(.unauthorized) }
    return fingerprint(token)
}
func response<T: Encodable>(_ value: T) throws -> Response {
    let res = Response(status: .ok, body: .init(data: try JSONEncoder().encode(value)))
    res.headers.contentType = .json; res.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
    return res
}
func configure(_ app: Application) async throws {
    // PUBLIC_ORIGIN accepts one origin or a comma-separated list, e.g.
    // "https://hex.example.com,http://10.0.0.39:8088" to serve a public hostname and a LAN address together.
    let insecureLAN = Environment.get("ALLOW_INSECURE_LAN") == "true"
    func validOrigin(_ origin: String) -> Bool {
        guard let url = URL(string: origin), let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil, url.path.isEmpty else { return false }
        return url.scheme == "https" || (url.scheme == "http" && (host == "localhost" || host == "127.0.0.1" || insecureLAN))
    }
    let origins = Set((Environment.get("PUBLIC_ORIGIN") ?? "").split(separator: ",")
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    guard let database = Environment.get("DATABASE_URL"), !origins.isEmpty, origins.allSatisfy(validOrigin) else {
        throw Abort(.internalServerError, reason: "Set DATABASE_URL and HTTPS PUBLIC_ORIGIN values (localhost HTTP is supported for development).")
    }
    app.http.server.configuration.hostname = "0.0.0.0"
    app.http.server.configuration.port = Int(Environment.get("PORT") ?? "8080") ?? 8080
    app.routes.defaultMaxBodySize = "16kb"
    app.middleware.use(SafeErrors())
    try app.databases.use(.postgres(url: database), as: .psql)
    app.migrations.add(CreateRooms()); try await app.autoMigrate()
    let repository = Repository(db: app.db), hub = Hub(Repository(db: app.db))
    try await repository.cleanup()
    func authorizeOrigin(_ req: Request) throws {
        guard let origin = req.headers.first(name: .origin), origins.contains(origin) else {
            throw Abort(.forbidden, reason: "Origin is not allowed.")
        }
    }
    func setCookie(_ req: Request, _ res: Response, token: String, code: String) {
        let secure = req.headers.first(name: .origin)?.hasPrefix("https://") ?? true
        res.cookies[cookieName(code)] = .init(string: token, expires: Date().addingTimeInterval(30 * 86400),
            maxAge: 30 * 86400, path: "/", isSecure: secure, isHTTPOnly: true, sameSite: .strict)
    }
    app.get("api", "health") { req async throws -> Response in
        _ = try await RoomRow.query(on: req.db).count()
        return try response(["status": "ok", "protocol": "1"])
    }
    app.post("api", "lobbies") { req async throws -> Response in
        try authorizeOrigin(req); try await hub.limit("create:" + clientAddress(req), maximum: 20)
        let input = try req.content.decode(CreateInput.self), token = credential()
        let snapshot = try await hub.create(name: input.name, count: input.count, hash: fingerprint(token))
        let res = try response(snapshot); setCookie(req, res, token: token, code: snapshot.room); return res
    }
    app.post("api", "lobbies", ":code", "join") { req async throws -> Response in
        try authorizeOrigin(req); try await hub.limit("join:" + clientAddress(req), maximum: 30)
        let code = req.parameters.get("code") ?? "", input = try req.content.decode(JoinInput.self), token = credential()
        let snapshot = try await hub.room(code).join(name: input.name, hash: fingerprint(token))
        let res = try response(snapshot); setCookie(req, res, token: token, code: code); await hub.publish(code); return res
    }
    app.get("api", "rooms", ":code") { req async throws -> Response in
        let code = req.parameters.get("code") ?? ""
        try await hub.limit("read:" + clientAddress(req), maximum: 600)
        return try await response(hub.snapshot(code, hash: hash(req, code: code)))
    }
    app.post("api", "rooms", ":code", "commands") { req async throws -> Response in
        try authorizeOrigin(req)
        let code = req.parameters.get("code") ?? "", message = try req.content.decode(ClientMessage.self)
        guard code == message.room else { throw Abort(.badRequest) }
        return try await response(hub.command(message, hash: hash(req, code: code)))
    }
    app.webSocket("ws", maxFrameSize: 16_384, shouldUpgrade: { req in
        req.eventLoop.makeFutureWithTask {
            try authorizeOrigin(req)
            try await hub.limit("socket:" + clientAddress(req), maximum: 120)
            let code = (try? req.query.get(String.self, at: "room")) ?? ""
            _ = try await hub.snapshot(code, hash: hash(req, code: code))
            return HTTPHeaders()
        }
    }, onUpgrade: { req, socket in
        Task {
            do { let code = try req.query.get(String.self, at: "room"); try await hub.attach(socket, code: code, hash: hash(req, code: code)) }
            catch { try? await socket.close() }
        }
    })
}
@main enum Entry {
    static func main() async throws {
        var env = try Environment.detect(); try LoggingSystem.bootstrap(from: &env)
        let app = try await Application.make(env)
        do { try await configure(app); try await app.execute(); try await app.asyncShutdown() }
        catch { try? await app.asyncShutdown(); throw error }
    }
}

import Foundation

public struct SaveData: Codable, Sendable {
    public static let currentVersion = 2
    public var version: Int = currentVersion
    public var state: GameState
    public init(state: GameState) { self.state = state }
    public func encoded() throws -> Data {
        try state.validate()
        return try JSONEncoder().encode(self)
    }
    public static func decode(_ data: Data) throws -> SaveData {
        var saved = try JSONDecoder().decode(Self.self, from: data)
        guard (1...currentVersion).contains(saved.version) else { throw RuleError("This save version is not supported.") }
        // v1's finite bank is intentionally ignored by GameState decoding.
        saved.version = currentVersion
        for i in saved.state.history.indices {
            saved.state.history[i].message = saved.state.history[i].message
                .replacingOccurrences(of: "Lumber", with: "Wood").replacingOccurrences(of: "Grain", with: "Wheat")
        }
        try saved.state.validate()
        return saved
    }
    public func write(to url: URL) throws { try encoded().write(to: url, options: .atomic) }
    public static func read(from url: URL) throws -> Self { try decode(Data(contentsOf: url)) }
}

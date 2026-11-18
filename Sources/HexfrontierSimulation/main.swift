import Foundation
import HexfrontierCore

struct Result: Codable {
    var seed: UInt64; var configuration: [String]; var winner: Int?; var turns: Int
    var actions: Int; var scores: [Int]; var seconds: Double; var failure: String?
}
let args = CommandLine.arguments
func argument(_ name: String, default value: String) -> String {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return value }; return args[i + 1]
}
let games = max(1, Int(argument("--games", default: "1000")) ?? 1000)
let firstSeed = UInt64(argument("--seed", default: "1")) ?? 1
let cap = max(100, Int(argument("--max-actions", default: "20000")) ?? 20000)
let output = argument("--output", default: "simulation-results.json")
var results: [Result] = []
var illegal = 0
for i in 0..<games {
    let seed = firstSeed &+ UInt64(i)
    let configurations: [[Difficulty]] = [[.easy, .easy, .easy], [.medium, .medium, .medium], [.hard, .hard, .hard], [.easy, .medium, .hard], [.hard, .medium, .easy, .hard]]
    var configuration = configurations[i % configurations.count]
    if args.contains("--benchmark") { configuration = i % 2 == 0 ? [.hard, .easy, .medium] : [.easy, .hard, .medium] }
    var engine = GameEngine(state: try GameState(players: configuration.enumerated().map { Player(name: "Bot \($0.offset + 1)", difficulty: $0.element) }, seed: seed))
    let start = Date(); var actions = 0; var failure: String?
    while engine.state.winner == nil && actions < cap {
        let p = engine.state.decisionPlayer
        let action = AIPlayer.choose(AIObservation(state: engine.state, player: p), difficulty: configuration[p])
        do { try engine.apply(action, by: p) } catch {
            failure = "Illegal action \(action): \(error)"; illegal += 1; break
        }
        actions += 1
    }
    if engine.state.winner == nil && failure == nil { failure = "Action cap reached; stalled game" }
    if failure != nil {
        try? SaveData(state: engine.state).write(to: URL(fileURLWithPath: "failure-\(seed).json"))
    }
    results.append(Result(seed: seed, configuration: configuration.map(\.rawValue), winner: engine.state.winner,
                          turns: engine.state.turn, actions: actions, scores: engine.state.players.indices.map { engine.state.score($0, hidden: true) },
                          seconds: Date().timeIntervalSince(start), failure: failure))
    if i % 25 == 0 || failure != nil { print("Game \(i + 1)/\(games), seed \(seed): \(failure ?? "completed in \(engine.state.turn) turns")") }
}
let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
try encoder.encode(results).write(to: URL(fileURLWithPath: output), options: .atomic)
let finished = results.filter { $0.winner != nil }
let times = results.map(\.seconds).sorted()
print("Completed: \(finished.count); stalled/failed: \(games - finished.count); illegal actions: \(illegal)")
print("Mean turns: \(Double(results.reduce(0) { $0 + $1.turns }) / Double(games)); median seconds: \(times[times.count / 2])")
for difficulty in Difficulty.allCases {
    let wins = finished.filter { $0.configuration[$0.winner!] == difficulty.rawValue }.count
    let seats = results.reduce(0) { $0 + $1.configuration.filter { $0 == difficulty.rawValue }.count }
    print("\(difficulty.rawValue): \(wins) wins / \(seats) seats")
}
if finished.count != games { throw RuleError("Simulation failures recorded in \(output).") }

import Foundation
import SwiftUI
import UIKit
import HexfrontierCore

struct Preferences: Codable {
    var fastAnimations = false
    var haptics = true
    var highContrast = false
    var confirmEnd = true
    var showLabels = true
    var hints = true
    var reducedMotion = false
    var zoomSensitivity = 1.0
    var soundVolume = 0.6
    var muted = false
}
struct Statistics: Codable {
    var recordedSeeds: [String] = []
    var played = 0; var won = 0; var turns = 0
    var roads = 0; var settlements = 0; var cities = 0; var trades = 0; var cards = 0
    var winsByDifficulty: [String: Int] = [:]
}
@MainActor final class GameStore: ObservableObject {
    @Published private(set) var engine: GameEngine?
    @Published var inGame = false
    @Published var busy = false
    @Published var error: String?
    @Published var lastEvents: [GameEvent] = []
    @Published var preferences: Preferences { didSet { persistPreferences() } }
    @Published private(set) var statistics: Statistics
    private var aiTask: Task<Void, Never>?
    private var session = UUID()
    private var matchID = UserDefaults.standard.string(forKey: "activeMatchID") ?? UUID().uuidString
    private let audio = AudioManager()
    private let directory: URL
    var state: GameState? { engine?.state }
    var humanDecision: Bool { state.map { $0.players[$0.decisionPlayer].difficulty == nil && $0.winner == nil } ?? false }
    var saveURL: URL { directory.appendingPathComponent("match-v1.json") }
    init() {
        directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Hexfrontier", isDirectory: true)
        preferences = UserDefaults.standard.data(forKey: "preferences").flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
        statistics = UserDefaults.standard.data(forKey: "statistics").flatMap { try? JSONDecoder().decode(Statistics.self, from: $0) } ?? Statistics()
        do {
            UserDefaults.standard.set(matchID, forKey: "activeMatchID")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: saveURL.path) { engine = GameEngine(state: try SaveData.read(from: saveURL).state) }
        } catch { self.error = "Your saved match could not be loaded. It has been left intact. \(error.localizedDescription)" }
    }
    func start(difficulties: [Difficulty], seed: UInt64, mode: BoardMode) {
        aiTask?.cancel(); aiTask = nil; busy = false; session = UUID()
        do {
            let names = ["Rowan", "Mira", "Ash"]
            let players = [Player(name: "You")] + difficulties.enumerated().map { Player(name: names[$0.offset], difficulty: $0.element) }
            let newState = try GameState(players: players, seed: seed, mode: mode)
            try SaveData(state: newState).write(to: saveURL)
            matchID = UUID().uuidString; UserDefaults.standard.set(matchID, forKey: "activeMatchID")
            engine = GameEngine(state: newState); inGame = true; lastEvents = []; scheduleAI()
        } catch { self.error = error.localizedDescription }
    }
    func resume() { inGame = true; if let state, state.winner != nil { record(state) }; scheduleAI() }
    func menu() { aiTask?.cancel(); aiTask = nil; busy = false; inGame = false; session = UUID() }
    func send(_ action: GameAction) {
        guard humanDecision, let state else { return }
        commit(action, player: state.decisionPlayer); scheduleAI()
    }
    private func commit(_ action: GameAction, player: Int) {
        guard var candidate = engine else { return }
        do {
            let events = try candidate.apply(action, by: player)
            // Save the committed candidate before exposing it; a write failure preserves the old state.
            try SaveData(state: candidate.state).write(to: saveURL)
            engine = candidate; lastEvents = events
            if let event = events.last { audio.play(event, volume: preferences.soundVolume, muted: preferences.muted) }
            if preferences.haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            if candidate.state.winner != nil { record(candidate.state) }
        } catch { self.error = error.localizedDescription }
    }
    func scheduleAI() {
        guard aiTask == nil, inGame, let state, state.winner == nil, !humanDecision else { return }
        let token = session
        aiTask = Task { [weak self] in
            guard let self else { return }
            self.busy = true
            var count = 0
            while !Task.isCancelled && self.session == token && self.inGame,
                  let snapshot = self.state, snapshot.winner == nil,
                  let difficulty = snapshot.players[snapshot.decisionPlayer].difficulty {
                count += 1
                if count > 500 { self.error = "AI safety limit reached. Return to the menu and resume; the match is saved."; break }
                let observation = AIObservation(state: snapshot, player: snapshot.decisionPlayer)
                let action = await Task.detached(priority: .userInitiated) { AIPlayer.choose(observation, difficulty: difficulty) }.value
                if Task.isCancelled || self.session != token { break }
                try? await Task.sleep(nanoseconds: self.preferences.fastAnimations ? 50_000_000 : 450_000_000)
                if Task.isCancelled || self.session != token { break }
                guard self.state?.revision == snapshot.revision else { continue }
                self.commit(action, player: snapshot.decisionPlayer)
                if self.state?.revision == snapshot.revision { break }
            }
            if self.session == token { self.busy = false; self.aiTask = nil }
        }
    }
    private func persistPreferences() { if let data = try? JSONEncoder().encode(preferences) { UserDefaults.standard.set(data, forKey: "preferences") } }
    private func record(_ state: GameState) {
        let key = matchID
        guard !statistics.recordedSeeds.contains(key) else { return }
        statistics.recordedSeeds.append(key); statistics.played += 1; statistics.turns += state.turn
        if state.winner == 0 {
            statistics.won += 1
            for difficulty in Set(state.players.compactMap(\.difficulty)) { statistics.winsByDifficulty[difficulty.rawValue, default: 0] += 1 }
        }
        for event in state.history where event.player == 0 {
            if event.message == "Built a road" { statistics.roads += 1 }
            if event.message == "Built a settlement" { statistics.settlements += 1 }
            if event.message == "Upgraded a city" { statistics.cities += 1 }
            if event.message == "Drew a development card" { statistics.cards += 1 }
            if event.kind == .trade && event.message.hasPrefix("Traded") { statistics.trades += 1 }
        }
        statistics.trades += state.history.filter { $0.kind == .trade && $0.message == "Accepted the trade" && ($0.player == 0 || $0.otherPlayer == 0) }.count
        if let data = try? JSONEncoder().encode(statistics) { UserDefaults.standard.set(data, forKey: "statistics") }
    }
}

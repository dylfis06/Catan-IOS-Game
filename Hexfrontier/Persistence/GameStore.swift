import Foundation
import SwiftUI
import UIKit
import HexfrontierCore

struct Preferences: Codable, Equatable {
    var fastAnimations = false // Legacy preference, retained for decoding existing installs.
    var playbackSpeed: PlaybackSpeed?
    var speed: PlaybackSpeed {
        get { playbackSpeed ?? (fastAnimations ? .instant : .normal) }
        set { playbackSpeed = newValue }
    }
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
    @Published private(set) var visibleState: GameState?
    @Published private(set) var engine: GameEngine?
    @Published var inGame = false
    @Published var busy = false
    @Published var error: String?
    @Published var lastEvents: [GameEvent] = []
    @Published private(set) var presenting = false
    @Published private(set) var announcement = ""
    @Published private(set) var announcedPlayer = 0
    @Published private(set) var ownDelta = Resources()
    @Published private(set) var diceRolling = false
    @Published private(set) var presentedRevision = 0
    private var presentationQueue = PresentationQueue()
    private var presentationTask: Task<Void, Never>?
    var inputEnabled: Bool { humanDecision && !presenting }
    @Published var preferences: Preferences { didSet { persistPreferences() } }
    @Published private(set) var statistics: Statistics
    private var aiTask: Task<Void, Never>?
    private var session = UUID()
    private var matchID = UserDefaults.standard.string(forKey: "activeMatchID") ?? UUID().uuidString
    private let audio = AudioManager()
    private let directory: URL
    var displayState: GameState? { visibleState ?? engine?.state }
    var state: GameState? { engine?.state }
    var humanDecision: Bool { state.map { $0.players[$0.decisionPlayer].difficulty == nil && $0.winner == nil } ?? false }
    var saveURL: URL { directory.appendingPathComponent("match-v1.json") }
    init() {
        let testing = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(testing ? "Hexfrontier-UITests" : "Hexfrontier", isDirectory: true)
        preferences = UserDefaults.standard.data(forKey: "preferences").flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
        statistics = UserDefaults.standard.data(forKey: "statistics").flatMap { try? JSONDecoder().decode(Statistics.self, from: $0) } ?? Statistics()
        do {
            UserDefaults.standard.set(matchID, forKey: "activeMatchID")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            #if DEBUG
            if testing {
                preferences = Preferences()
                try? FileManager.default.removeItem(at: saveURL)
                try installUITestScenario()
            }
            #endif
            if FileManager.default.fileExists(atPath: saveURL.path) { engine = GameEngine(state: try SaveData.read(from: saveURL).state) }
        } catch { self.error = "Your saved match could not be loaded. It has been left intact. \(error.localizedDescription)" }
    }
    #if DEBUG
    private func installUITestScenario() throws {
        let arguments = ProcessInfo.processInfo.arguments
        if let setting = arguments.first(where: { $0.hasPrefix("-speed-") }),
           let value = Int(setting.replacingOccurrences(of: "-speed-", with: "")), let speed = PlaybackSpeed(rawValue: value) {
            preferences.speed = speed
        }
        guard arguments.contains("-trade-unaffordable") || arguments.contains("-trade-all-ready") || arguments.contains("-game-actions") || arguments.contains("-roll-production") || arguments.contains("-placement-setup") || arguments.contains("-development-cards") else { return }
        var state = try GameState(players: [Player(name: "You"), Player(name: "Rowan", difficulty: .medium), Player(name: "Mira", difficulty: .medium)], seed: 42)
        state.active = 0; state.phase = .actions; state.turn = 1
        state.players[0].resources = Resources(2, 0)
        state.players[1].resources = Resources(0, 2)
        state.players[2].resources = Resources(0, 2)
        if arguments.contains("-development-cards") {
            for kind in DevelopmentCard.allCases {
                if let index = state.deck.firstIndex(of: kind) { state.deck.remove(at: index) }
                state.players[0].cards.append(HeldCard(kind, turn: kind == .knight ? state.turn : 0))
            }
        }
        if arguments.contains("-placement-setup") {
            state.phase = .setupSettlement; state.turn = 0
            state.setupOrder = [0, 1, 2, 2, 1, 0]; state.setupIndex = 0
            state.players[0].resources = Resources()
            state.players[1].resources = Resources()
            state.players[2].resources = Resources()
            preferences.speed = .instant
        }
        if arguments.contains("-roll-production") {
            state.phase = .preRoll
            let tile = state.board.hexes.first { $0.number == 2 }!
            state.buildings[tile.vertices[0]] = Building(owner: 0)
            for seed in UInt64(0)..<10000 {
                var rng = SeededRandom(seed: seed)
                if rng.index(6) + rng.index(6) + 2 == 2 { state.random = SeededRandom(seed: seed); break }
            }
        }
        var fixture = GameEngine(state: state)
        if arguments.contains("-trade-unaffordable") {
            // The active bot requests three lumber from a human who owns two.
            state.active = 1
            fixture = GameEngine(state: state)
            try fixture.apply(.offer(to: 0, give: .one(.brick), take: .one(.lumber, 3)), by: 1)
        } else if arguments.contains("-trade-all-ready") {
            try fixture.apply(.offerAll(give: .one(.lumber), take: .one(.brick)), by: 0)
            try fixture.apply(.respond(accept: true), by: 1)
            try fixture.apply(.respond(accept: true), by: 2)
        }
        try SaveData(state: fixture.state).write(to: saveURL)
        inGame = true
    }
    #endif
    func start(difficulties: [Difficulty], seed: UInt64, mode: BoardMode) {
        stopPlayback(); aiTask?.cancel(); aiTask = nil; busy = false; session = UUID()
        do {
            let names = ["Rowan", "Mira", "Ash"]
            let players = [Player(name: "You")] + difficulties.enumerated().map { Player(name: names[$0.offset], difficulty: $0.element) }
            let newState = try GameState(players: players, seed: seed, mode: mode)
            try SaveData(state: newState).write(to: saveURL)
            matchID = UUID().uuidString; UserDefaults.standard.set(matchID, forKey: "activeMatchID")
            engine = GameEngine(state: newState); visibleState = newState; inGame = true; lastEvents = []; announceTurn(newState); scheduleAI()
        } catch { self.error = error.localizedDescription }
    }
    func resume() { visibleState = state; inGame = true; if let state { announceTurn(state) }; if let state, state.winner != nil { record(state) }; scheduleAI() }
    func menu() { stopPlayback(); aiTask?.cancel(); aiTask = nil; busy = false; inGame = false; session = UUID() }
    func send(_ action: GameAction, expectedRevision: Int? = nil, tradeID: Int? = nil) {
        guard inputEnabled, let state else { return }
        if let expectedRevision, state.revision != expectedRevision { return }
        if let tradeID, (state.broadcastTrade?.id ?? state.trade?.id) != tradeID { return }
        commit(action, player: state.decisionPlayer, tradeID: tradeID); scheduleAI()
    }
    private func commit(_ action: GameAction, player: Int, tradeID: Int? = nil) {
        guard var candidate = engine else { return }
        do {
            let previous = candidate.state
            let events = try candidate.apply(action, by: player,
                commandID: "\(session.uuidString):\(previous.revision):\(player)", expectedRevision: previous.revision, expectedTradeID: tradeID)
            guard !events.isEmpty else { return }
            // Save the committed candidate before exposing it; a write failure preserves the old state.
            try SaveData(state: candidate.state).write(to: saveURL)
            visibleState = previous
            engine = candidate
            presentationQueue.enqueue(PresentationBatch(before: previous, after: candidate.state, events: events, viewer: 0))
            startPlayback()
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
                if let presentationTask = self.presentationTask { await presentationTask.value }
                if Task.isCancelled || self.session != token { break }
                count += 1
                if count > 500 { self.error = "AI safety limit reached. Return to the menu and resume; the match is saved."; break }
                let observation = AIObservation(state: snapshot, player: snapshot.decisionPlayer)
                let action = await Task.detached(priority: .userInitiated) { AIPlayer.choose(observation, difficulty: difficulty) }.value
                if Task.isCancelled || self.session != token { break }
                await Task.yield()
                if Task.isCancelled || self.session != token { break }
                guard self.state?.revision == snapshot.revision else { continue }
                self.commit(action, player: snapshot.decisionPlayer)
                if self.state?.revision == snapshot.revision { break }
            }
            if self.session == token { self.busy = false; self.aiTask = nil }
        }
    }
    private func announceTurn(_ state: GameState) {
        announcedPlayer = state.active
        announcement = state.active == 0 ? "Your Turn" : "\(state.players[state.active].name)'s Turn"
    }
    private func stopPlayback() {
        presentationTask?.cancel(); presentationTask = nil
        presentationQueue = PresentationQueue(); visibleState = state; presenting = false; diceRolling = false; ownDelta = Resources(); lastEvents = []
    }
    private func startPlayback() {
        guard presentationTask == nil else { return }
        presenting = true
        let token = session
        presentationTask = Task { [weak self] in
            guard let self else { return }
            while let batch = self.presentationQueue.next(), !Task.isCancelled, self.session == token {
                // One command at a time. Dice settle before synchronized production/deltas.
                self.lastEvents = []
                if let dice = batch.events.first(where: { $0.kind == .dice }) {
                    self.announcedPlayer = dice.player
                    self.announcement = "\(self.state?.players[dice.player].name ?? "Player") is rolling"
                    self.diceRolling = true
                    await self.waitForPresentation(base: PlaybackSpeed.fast.actionPause)
                    if Task.isCancelled || self.session != token { return }
                    self.diceRolling = false
                }
                self.visibleState = self.state
                self.lastEvents = batch.events
                self.ownDelta = batch.ownDelta
                self.presentedRevision += 1
                for event in batch.events {
                    if Task.isCancelled || self.session != token { return }
                    self.announcedPlayer = event.player
                    let name = self.state?.players[event.player].name ?? "Player"
                    self.announcement = event.kind == .turn ? (event.player == 0 ? "Your Turn" : "\(name)'s Turn") : "\(name) · \(event.message)"
                    self.audio.play(event, volume: self.preferences.soundVolume, muted: self.preferences.muted)
                    await self.waitForPresentation(base: event.kind == .dice ? PlaybackSpeed.fast.highlightDuration : PlaybackSpeed.fast.actionPause)
                }
                self.ownDelta = Resources()
                await Task.yield() // Instant still yields to input/rendering between commands.
            }
            if self.session == token { self.presenting = false; self.presentationTask = nil }
        }
    }
    private func waitForPresentation(base: Double) async {
        var progress = 0.0
        while progress < 1 && !Task.isCancelled {
            let duration = base * preferences.speed.multiplier
            if duration == 0 { return }
            // Read settings every slice, so switching to Instant takes effect promptly.
            let slice = min(0.05, duration * (1 - progress))
            try? await Task.sleep(nanoseconds: UInt64(slice * 1_000_000_000))
            progress += slice / duration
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

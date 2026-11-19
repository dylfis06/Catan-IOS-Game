import SwiftUI
import HexfrontierCore

struct RootView: View {
    @EnvironmentObject var store: GameStore
    @State private var sheet: String?
    @State private var showReplace = false
    var body: some View {
        ZStack {
            Theme.ocean.ignoresSafeArea()
            if store.inGame { GameView() } else {
                GeometryReader { geometry in
                    ScrollView {
                        VStack(spacing: 24) {
                            Spacer(minLength: 25)
                            Image(systemName: "hexagon.fill").font(.system(size: 76)).foregroundStyle(Theme.gold)
                                .overlay(Image(systemName: "mountain.2.fill").font(.system(size: 34)).foregroundStyle(Theme.ocean))
                            VStack(spacing: 8) {
                                Text("HEXFRONTIER").font(.system(size: 38, weight: .light, design: .serif)).tracking(3).minimumScaleFactor(0.5).lineLimit(1)
                                Text("AN ISLAND. A RIVALRY. YOUR LEGACY.").font(.caption).tracking(2).foregroundStyle(Theme.gold)
                            }
                            Text("Set sail for a new beginning. Build a thriving island settlement, negotiate with rivals, and shape the frontier.")
                                .font(.system(.body, design: .serif)).multilineTextAlignment(.center).foregroundStyle(Theme.parchment.opacity(0.7)).frame(maxWidth: 380)
                            VStack(spacing: 12) {
                                Button { if store.state != nil && store.state?.winner == nil { showReplace = true } else { sheet = "setup" } } label: { Label("New expedition", systemImage: "sun.horizon.fill").frame(maxWidth: .infinity) }.buttonStyle(FrontierButton(primary: true)).accessibilityIdentifier("newGame")
                                if store.state != nil { Button { store.resume() } label: { Label("Continue expedition", systemImage: "arrow.right").frame(maxWidth: .infinity) }.buttonStyle(FrontierButton()) }
                                HStack { Button("How to play") { sheet = "rules" }; Button("Statistics") { sheet = "stats" }; Button { sheet = "settings" } label: { Image(systemName: "gearshape") }.accessibilityLabel("Settings") }.buttonStyle(FrontierButton())
                            }.frame(maxWidth: 440)
                            Text("OFFLINE • 3–4 PLAYERS • ORIGINAL TABLETOP STRATEGY").font(.system(size: 9, weight: .medium)).tracking(1.3).foregroundStyle(.secondary)
                            Spacer(minLength: 25)
                        }.padding(24).frame(maxWidth: .infinity).frame(minHeight: geometry.size.height)
                    }
                }
            }
        }.foregroundStyle(Theme.parchment)
            .sheet(isPresented: Binding(get: { sheet != nil }, set: { if !$0 { sheet = nil } })) {
                NavigationStack {
                    Group { switch sheet {
                    case "setup": SetupView()
                    case "settings": SettingsView()
                    case "stats": StatisticsView()
                    default: RulesView()
                    } }.toolbar { ToolbarItem(placement: .topBarTrailing) { if sheet != "setup" { Button("Done") { sheet = nil } } } }
                }.tint(Theme.gold)
            }
            .confirmationDialog("Replace the unfinished saved expedition?", isPresented: $showReplace, titleVisibility: .visible) { Button("Replace and configure", role: .destructive) { sheet = "setup" } }
            .alert("Expedition notice", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) { Button("OK") { store.error = nil } } message: { Text(store.error ?? "") }
    }
}
struct SetupView: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.dismiss) var dismiss
    @State private var count = 3
    @State private var levels: [Difficulty] = [.easy, .medium, .hard]
    @State private var seed = ""
    @State private var mode = BoardMode.balanced
    @AppStorage("playerColorOffset") private var savedPlayerColor = 0
    @State private var playerColor = 0
    @State private var starting = false
    private var validSeed: Bool { seed.isEmpty || UInt64(seed) != nil }
    var body: some View {
        Form {
            Section("Your expedition") {
                Picker("Players", selection: $count) { Text("3 players").tag(3); Text("4 players").tag(4) }.pickerStyle(.segmented)
                Picker("Your pieces", selection: $playerColor) {
                    Text("Coral").tag(0); Text("Sky blue").tag(1); Text("Gold").tag(2); Text("Lavender").tag(3)
                }
                ForEach(0..<(count - 1), id: \.self) { i in
                    Picker("Rival \(i + 1)", selection: $levels[i]) { ForEach(Difficulty.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) } }
                }
            }
            Section("Island") {
                Picker("Board", selection: $mode) { Text("Balanced").tag(BoardMode.balanced); Text("Variable spiral").tag(BoardMode.variable) }
                TextField("Optional numeric seed", text: $seed).keyboardType(.numberPad)
                Text("Balanced boards separate the most productive number tokens. A seed lets you revisit the same island.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                PlaybackSpeedPicker()
                if !validSeed { Text("Enter a whole-number seed between 0 and \(UInt64.max), or leave it empty.").foregroundStyle(.red) }
            }
        }.navigationTitle("New expedition")
            .onAppear { playerColor = savedPlayerColor }
            .interactiveDismissDisabled(starting)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel("Cancel new game").disabled(starting)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        guard validSeed, !starting else { return }
                        starting = true
                        store.start(difficulties: Array(levels.prefix(count - 1)), seed: UInt64(seed) ?? UInt64.random(in: 1...UInt64.max), mode: mode)
                        if store.inGame { savedPlayerColor = playerColor; dismiss() }
                        else { starting = false }
                    }.disabled(!validSeed || starting).accessibilityIdentifier("startGame")
                }
            }
    }
}
struct SettingsView: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        Form {
            Section("Pace & feedback") { PlaybackSpeedPicker(); Toggle("Haptics", isOn: $store.preferences.haptics) }
            Section("Original sound cues") { Toggle("Mute", isOn: $store.preferences.muted); Slider(value: $store.preferences.soundVolume, in: 0...1) { Text("Sound effects volume") }.accessibilityLabel("Sound effects volume") }
            Section("Accessibility") { Toggle("High contrast", isOn: $store.preferences.highContrast); Toggle("Reduce motion", isOn: $store.preferences.reducedMotion); Toggle("Terrain labels", isOn: $store.preferences.showLabels); Toggle("Rule hints", isOn: $store.preferences.hints); Slider(value: $store.preferences.zoomSensitivity, in: 0.5...2) { Text("Zoom sensitivity") } }
            Section { Text("System Reduce Motion is also respected. Player pieces use both color and numbered badges. Original synthesized sound cues follow the device’s silent mode. Background music is not included.").font(.caption) }
        }.navigationTitle("Settings")
    }
}
struct StatisticsView: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        List {
            LabeledContent("Completed expeditions", value: "\(store.statistics.played)")
            LabeledContent("Victories", value: "\(store.statistics.won)")
            LabeledContent("Win rate", value: store.statistics.played == 0 ? "—" : "\(store.statistics.won * 100 / store.statistics.played)%")
            LabeledContent("Average turns", value: store.statistics.played == 0 ? "—" : "\(store.statistics.turns / store.statistics.played)")
            LabeledContent("Roads built", value: "\(store.statistics.roads)")
            LabeledContent("Settlements built", value: "\(store.statistics.settlements)")
            LabeledContent("Cities built", value: "\(store.statistics.cities)")
            LabeledContent("Trades", value: "\(store.statistics.trades)")
            LabeledContent("Development cards", value: "\(store.statistics.cards)")
            ForEach(Difficulty.allCases, id: \.self) { d in LabeledContent("Wins against \(d.rawValue)", value: "\(store.statistics.winsByDifficulty[d.rawValue, default: 0])") }
            Text("Lifetime totals are recorded when an expedition finishes.").font(.caption)
        }.navigationTitle("Your legacy")
    }
}
struct RulesView: View {
    let sections = [
        ("Your goal", "Reach 10 points on your own turn. Settlements score 1, cities score 2, and the road and army awards score 2 each. Hidden victory cards also count."),
        ("A new island", "Place a settlement and a connected road, then repeat in reverse player order. Keep at least one empty intersection between buildings. Your second settlement provides starting resources."),
        ("Production", "Roll two dice. Every matching terrain produces for adjacent buildings: one card for a settlement, two for a city. The robber blocks its terrain. Pips show how often a number is expected to roll."),
        ("Build", "A road costs wood and brick. A settlement costs wood, brick, wool and wheat. A city costs two wheat and three ore. Choose a build, tap a highlighted location, then confirm."),
        ("Trading & ports", "On your turn exchange cards with the bank or propose a deal to a rival. Standard bank trades cost four of one resource. A coastal building can unlock a 3:1 port or a specialized 2:1 port. Roads alone do not grant port access."),
        ("Development", "Pay wool, wheat and ore to draw a card. Play at most one older action card each turn, even before rolling. A Knight moves the robber; Road Building grants up to two roads; Monopoly collects one resource from rivals; Year of Plenty takes any two resources. Victory cards score privately, including on the purchase turn."),
        ("The robber", "On seven, anyone holding more than seven cards returns half, rounded down. Then move the robber to another terrain and choose an adjacent rival to lose a random card. Knights skip discarding."),
        ("Longest Road", "The longest uninterrupted route of at least five roads earns two points. Branches do not add together; each road counts once. Rival buildings break routes. A tie keeps the existing holder; a broken route can leave the award unclaimed."),
        ("Largest Army", "Play three Knights to claim the army award. A rival must play strictly more to take it."),
        ("Unlimited bank", "Hexfrontier intentionally uses an unlimited resource bank. Every unblocked building receives its full production. Bank trades and Year of Plenty never run out. Your personal hand is still limited to resources you actually own."),
        ("Board controls", "Tap a highlighted road, intersection or terrain to select it. Drag to pan, pinch to zoom, or double-tap to reset. The Locations list offers the same legal choices without precise board tapping.")
    ]
    var body: some View {
        List {
            Section("Resources") {
                ForEach(Resource.allCases, id: \.self) { resource in
                    HStack { ResourceIcon(resource: resource); Text(resource.name) }
                }
            }
            ForEach(sections, id: \.0) { title, detail in Section(title) { Text(detail).font(.body) } }
        }.navigationTitle("Field guide")
    }
}

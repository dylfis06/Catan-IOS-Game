import SwiftUI
import SpriteKit
import HexfrontierCore

struct GameView: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var scene = BoardScene(size: CGSize(width: 700, height: 600))
    @State private var placement: Placement?
    @State private var selected: GameAction?
    @State private var sheet: String?
    @State private var confirmEnd = false
    @State private var bundle = Resources()
    @State private var secondBundle = Resources()
    @State private var recipient = 1
    @State private var give = Resource.lumber
    @State private var take = Resource.ore
    var body: some View {
        GeometryReader { geometry in
            if let state = store.state {
                let landscape = geometry.size.width > geometry.size.height
                VStack(spacing: 8) {
                    header(state)
                    if landscape {
                        HStack(spacing: 12) {
                            board(state)
                            ScrollView { controls(state) }.frame(width: min(350, geometry.size.width * 0.36))
                        }
                    } else {
                        board(state).frame(minHeight: 160)
                        ScrollView { controls(state) }.frame(maxHeight: geometry.size.height * 0.43)
                    }
                }.padding(10)
                    .onAppear { refresh(state) }
                    .onDisappear { scene.select = nil }
                    .onChange(of: state.revision) { _, _ in selected = nil; bundle = Resources(); secondBundle = Resources(); refresh(state) }
                    .onChange(of: placement) { _, _ in refresh(state) }
                    .onChange(of: store.preferences.highContrast) { _, _ in refresh(state) }
                    .onChange(of: store.preferences.showLabels) { _, _ in refresh(state) }
                    .onChange(of: store.preferences.reducedMotion) { _, _ in refresh(state) }
                    .onChange(of: store.preferences.zoomSensitivity) { _, _ in refresh(state) }
                    .onChange(of: reduceMotion) { _, _ in refresh(state) }
                    .sheet(isPresented: Binding(get: { sheet != nil }, set: { if !$0 { sheet = nil } })) {
                        NavigationStack {
                            Group {
                                switch sheet {
                                case "trade": tradePanel(state)
                                case "cards": cardsPanel(state)
                                case "history": List(Array(state.history.enumerated().reversed()), id: \.offset) { _, event in Text("\(state.players[event.player].name) · \(event.message)") }.navigationTitle("Expedition journal")
                                case "settings": SettingsView()
                                case "locations": locations(state)
                                default: RulesView()
                                }
                            }.toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { sheet = nil } } }
                        }.tint(Theme.gold)
                    }
                    .confirmationDialog("End your turn?", isPresented: $confirmEnd, titleVisibility: .visible) { Button("End turn") { store.send(.endTurn) } }
            }
        }
    }
    private func header(_ state: GameState) -> some View {
        VStack(spacing: 8) {
            HStack {
                Button { store.menu() } label: { Image(systemName: "pause.fill") }.accessibilityLabel("Save and return to menu")
                Text("HEXFRONTIER").font(.system(.headline, design: .serif)).tracking(2)
                Spacer()
                Text("TURN \(state.turn)").font(.caption.monospacedDigit()).foregroundStyle(Theme.gold)
                Menu { Button("Field guide") { sheet = "rules" }; Button("Settings") { sheet = "settings" }; Button("Journal") { sheet = "history" }; Button("Reset camera") { scene.resetCamera() } } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Game options")
            }.buttonStyle(FrontierButton())
            HStack(spacing: 6) {
                ForEach(state.players.indices, id: \.self) { p in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) { Text("\(p + 1)").font(.caption2.bold()).padding(3).background(Theme.players[p], in: Circle()).foregroundStyle(Theme.ocean); Text(state.players[p].name).font(.caption.bold()); Spacer(minLength: 0); Text("\(state.score(p, hidden: p == 0 || state.winner != nil)) VP").font(.caption.bold()) }
                        Text("\(state.players[p].resources.total) cards · \(state.players[p].cards.count) dev").font(.system(size: 10)).foregroundStyle(.secondary)
                        if state.longestRoad == p || state.largestArmy == p { Text((state.longestRoad == p ? "⌁ Road " : "") + (state.largestArmy == p ? "⚑ Army" : "")).font(.system(size: 9)).foregroundStyle(Theme.gold) }
                    }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
                        .background(state.active == p ? Theme.players[p].opacity(0.17) : Theme.panel, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(state.active == p ? Theme.players[p] : .clear))
                }
            }
        }
    }
    private func board(_ state: GameState) -> some View {
        ZStack(alignment: .bottomLeading) {
            SpriteView(scene: scene, options: [.allowsTransparency]).clipShape(RoundedRectangle(cornerRadius: 20))
                .accessibilityLabel("Island game board. Use Locations for accessible placement choices.")
            HStack {
                Button { scene.resetCamera() } label: { Image(systemName: "scope") }.accessibilityLabel("Reset board camera")
                if placement != nil && store.humanDecision { Button("Locations") { sheet = "locations" } }
                Spacer()
                if !state.dice.isEmpty { Text(state.dice.map { String($0) }.joined(separator: " + ")).font(.system(.title3, design: .rounded, weight: .bold)).padding(10).background(Theme.parchment, in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(Theme.ocean).accessibilityLabel("Dice: \(state.dice.reduce(0, +))") }
            }.buttonStyle(FrontierButton()).padding(10)
        }
    }
    private func controls(_ state: GameState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let winner = state.winner {
                victory(state, winner: winner)
            } else {
                HStack { Circle().fill(Theme.players[state.decisionPlayer]).frame(width: 8, height: 8); Text("\(state.players[state.decisionPlayer].name) · \(state.phase.label)").font(.subheadline.bold()); if store.busy { ProgressView().tint(Theme.gold) } }
                ResourceStrip(hand: state.players[0].resources)
                if let event = store.lastEvents.last { Text("\(state.players[event.player].name) · \(event.message)").font(.caption).foregroundStyle(Theme.gold).accessibilityAddTraits(.updatesFrequently) }
                if store.humanDecision { humanControls(state) }
                else { Text("Your rivals are considering their next move.").font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
    @ViewBuilder private func humanControls(_ state: GameState) -> some View {
        let legal = state.legalActions(for: 0)
        switch state.phase {
        case .setupSettlement, .setupRoad, .robber, .freeRoads:
            if store.preferences.hints { Text(state.phase == .robber ? "Select another terrain. The robber blocks production and may let you take a card." : "Tap a glowing location, then confirm your choice.").font(.caption).foregroundStyle(.secondary) }
            selectionPanel()
            if state.phase == .freeRoads { Button("Finish road building") { store.send(.finishRoads) }.buttonStyle(FrontierButton()) }
        case .preRoll:
            HStack { Button("Roll dice") { store.send(.roll) }.buttonStyle(FrontierButton(primary: true)).accessibilityIdentifier("rollDice"); Button("Development cards") { sheet = "cards" }.buttonStyle(FrontierButton()) }
        case .actions:
            HStack(spacing: 6) {
                Menu("Build") {
                    Button("Road · Lumber + Brick") { placement = .road }.disabled(!legal.contains { if case .road = $0 { return true }; return false })
                    Button("Settlement · Lumber + Brick + Wool + Grain") { placement = .settlement }.disabled(!legal.contains { if case .settlement = $0 { return true }; return false })
                    Button("City · 3 Ore + 2 Grain") { placement = .city }.disabled(!legal.contains { if case .city = $0 { return true }; return false })
                    Button("Development · Ore + Wool + Grain") { store.send(.buyCard) }.disabled(!legal.contains(.buyCard))
                }.buttonStyle(FrontierButton(primary: true))
                Button("Trade") { bundle = Resources(); secondBundle = Resources(); sheet = "trade" }.buttonStyle(FrontierButton())
                Button("Cards") { sheet = "cards" }.buttonStyle(FrontierButton())
                Button { if store.preferences.confirmEnd { confirmEnd = true } else { store.send(.endTurn) } } label: { Image(systemName: "arrow.right") }.buttonStyle(FrontierButton()).accessibilityLabel("End turn")
            }
            if placement != nil { selectionPanel() }
        case .discard:
            Text("Choose \(state.discards[0] ?? 0) cards to return (selected \(bundle.total)).").font(.subheadline)
            resourceSelection($bundle, limits: state.players[0].resources)
            Button("Return selected cards") { store.send(.discard(bundle)) }.buttonStyle(FrontierButton(primary: true)).disabled(bundle.total != state.discards[0])
        case .steal:
            ForEach(state.victims(), id: \.self) { p in Button("Take a random card from \(state.players[p].name)") { store.send(.steal(p)) }.buttonStyle(FrontierButton(primary: true)) }
        case .monopoly:
            ForEach(Resource.allCases, id: \.self) { r in Button("Collect \(r.name)") { store.send(.monopoly(r)) }.buttonStyle(FrontierButton()) }
        case .plenty:
            Text("Choose \(min(2, state.bank.total)) bank cards (selected \(bundle.total)).").font(.subheadline)
            resourceSelection($bundle, limits: state.bank)
            Button("Collect cards") { store.send(.plenty(bundle)) }.buttonStyle(FrontierButton(primary: true)).disabled(bundle.total != min(2, state.bank.total))
        case .trade:
            if let offer = state.trade {
                Text("\(state.players[offer.proposer].name) offers \(offer.give.description) for your \(offer.take.description).").font(.subheadline)
                HStack { Button("Accept") { store.send(.respond(accept: true)) }.disabled(!state.players[0].resources.contains(offer.take)); Button("Decline") { store.send(.respond(accept: false)) } }.buttonStyle(FrontierButton(primary: true))
                if offer.counters < 2 {
                    DisclosureGroup("Counteroffer") {
                        Text("You give"); resourceSelection($bundle, limits: state.players[0].resources)
                        Text("You request"); resourceSelection($secondBundle, limits: Resources(19, 19, 19, 19, 19))
                        Button("Send counteroffer") { store.send(.counter(give: bundle, take: secondBundle)) }.buttonStyle(FrontierButton()).disabled(!validExchange)
                    }
                }
            }
        case .gameOver: EmptyView()
        }
    }
    private var validExchange: Bool { bundle.total > 0 && secondBundle.total > 0 && Resource.allCases.allSatisfy { bundle[$0] == 0 || secondBundle[$0] == 0 } }
    private func selectionPanel() -> some View {
        HStack {
            Text(selected.map(actionName) ?? "Select a \(placement?.rawValue ?? "location")").font(.caption)
            Spacer()
            Button("Cancel") { selected = nil; if store.state?.phase == .actions { placement = nil } }.buttonStyle(FrontierButton())
            Button("Confirm") { if let selected { store.send(selected); self.selected = nil; if store.state?.phase == .actions { placement = nil } } }.buttonStyle(FrontierButton(primary: true)).disabled(selected == nil)
        }
    }
    private func resourceSelection(_ value: Binding<Resources>, limits: Resources) -> some View {
        VStack(spacing: 2) {
            ForEach(Resource.allCases, id: \.self) { r in
                Stepper(value: Binding(get: { value.wrappedValue[r] }, set: { value.wrappedValue[r] = $0 }), in: 0...max(0, limits[r])) {
                    Label("\(r.name): \(value.wrappedValue[r]) / \(limits[r])", systemImage: r.symbol).font(.caption)
                }.frame(minHeight: 40)
            }
        }
    }
    private func tradePanel(_ state: GameState) -> some View {
        Form {
            Section("Bank & ports") {
                Picker("Give", selection: $give) { ForEach(Resource.allCases, id: \.self) { Text("\($0.name) (\(state.ratio(0, resource: $0)):1)").tag($0) } }
                Picker("Receive", selection: $take) { ForEach(Resource.allCases, id: \.self) { Text("\($0.name) · \(state.bank[$0]) in bank").tag($0) } }
                Button("Give \(state.ratio(0, resource: give)) \(give.name) → Take 1 \(take.name)") { store.send(.bank(give: give, take: take)) }.disabled(!state.legalActions(for: 0).contains(.bank(give: give, take: take)))
            }
            Section("Negotiate with a rival") {
                Picker("Rival", selection: $recipient) { ForEach(1..<state.players.count, id: \.self) { Text(state.players[$0].name).tag($0) } }
                Text("You give").font(.headline); resourceSelection($bundle, limits: state.players[0].resources)
                Text("You request").font(.headline); resourceSelection($secondBundle, limits: Resources(19, 19, 19, 19, 19))
                Button("Propose trade") { let offer = GameAction.offer(to: recipient, give: bundle, take: secondBundle); sheet = nil; store.send(offer) }.disabled(!validExchange || state.offersThisTurn >= 8)
            }
        }.navigationTitle("Trading post")
    }
    private func cardsPanel(_ state: GameState) -> some View {
        List {
            Section { Text("Play one action card per turn. Newly purchased cards wait until your next turn. Victory points count immediately.") }
            ForEach(DevelopmentCard.allCases, id: \.self) { kind in
                let count = state.players[0].cards.filter { $0.kind == kind }.count
                if count > 0 {
                    HStack { Text(kind.name); Spacer(); Text("×\(count)"); if kind != .victoryPoint { Button("Play") { sheet = nil; store.send(.play(kind)) }.disabled(!state.playableCards(0).contains(kind)) } }
                }
            }
            if state.players[0].cards.isEmpty { Text("Your development hand is empty.") }
        }.navigationTitle("Development cards")
    }
    private func locations(_ state: GameState) -> some View {
        List {
            ForEach(Array(state.legalActions(for: 0).filter(matchesPlacement).enumerated()), id: \.offset) { _, action in
                Button { selected = action; sheet = nil } label: { VStack(alignment: .leading) { Text(actionName(action)); Text(locationDetail(action, state)).font(.caption).foregroundStyle(.secondary) } }
            }
        }.navigationTitle("Legal locations")
    }
    private func matchesPlacement(_ action: GameAction) -> Bool {
        switch action { case .settlement: return placement == .settlement; case .city: return placement == .city; case .road: return placement == .road; case .moveRobber: return placement == .robber; default: return false }
    }
    private func actionName(_ action: GameAction) -> String {
        switch action { case .settlement(let v): return "Settlement at intersection \(v + 1)"; case .city(let v): return "City at intersection \(v + 1)"; case .road(let e): return "Road on edge \(e + 1)"; case .moveRobber(let h): return "Robber on terrain \(h + 1)"; default: return "Confirm action" }
    }
    private func locationDetail(_ action: GameAction, _ state: GameState) -> String {
        let hexes: [Int]
        switch action { case .settlement(let v), .city(let v): hexes = state.board.vertices[v].hexes; case .road(let e): hexes = state.board.edges[e].hexes; case .moveRobber(let h): hexes = [h]; default: hexes = [] }
        return hexes.map { h in "\(state.board.hexes[h].resource?.name ?? "Desert") \(state.board.hexes[h].number.map(String.init) ?? "")" }.joined(separator: " · ")
    }
    private func victory(_ state: GameState, winner: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "crown.fill").font(.largeTitle).foregroundStyle(Theme.gold)
            Text("\(state.players[winner].name) claimed the frontier").font(.system(.title2, design: .serif))
            ForEach(state.players.indices, id: \.self) { p in
                VStack(alignment: .leading) {
                    Text("\(state.players[p].name) · \(state.score(p, hidden: true)) points").bold()
                    Text("\(state.buildingCount(p, city: false)) settlements · \(state.buildingCount(p, city: true)) cities · \(state.players[p].cards.filter { $0.kind == .victoryPoint }.count) hidden VP\(state.longestRoad == p ? " · Longest Road" : "")\(state.largestArmy == p ? " · Largest Army" : "")").font(.caption)
                }
            }
            HStack { Button("Rematch") { store.start(difficulties: state.players.dropFirst().compactMap(\.difficulty), seed: UInt64.random(in: 1...UInt64.max), mode: .balanced) }; Button("Main menu") { store.menu() } }.buttonStyle(FrontierButton(primary: true))
        }.frontierPanel()
    }
    private func refresh(_ state: GameState) {
        switch state.phase { case .setupSettlement: placement = .settlement; case .setupRoad, .freeRoads: placement = .road; case .robber: placement = .robber; case .actions: break; default: placement = nil }
        scene.select = { action in selected = action }
        scene.update(state: state, placement: placement, preferences: store.preferences, reduceMotion: reduceMotion, events: store.lastEvents)
    }
}

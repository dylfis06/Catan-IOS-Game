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
    @State private var recipient = -1
    @State private var give = Resource.lumber
    @State private var take = Resource.ore
    var body: some View {
        GeometryReader { geometry in
            if let state = store.state {
                board(state)
                    .overlay(alignment: .top) { header(state).padding(8).background(overlayMeasure("top")) }
                    .overlay(alignment: .bottom) { dock(state, landscape: geometry.size.width > geometry.size.height).padding(8).background(overlayMeasure("bottom")) }
                    .onPreferenceChange(BoardOverlayHeights.self) { heights in
                        scene.setOverlayInsets(top: heights["top"] ?? 64, bottom: heights["bottom"] ?? 150)
                    }
                    .onAppear { refresh(state); showDecision(state) }
                    .onDisappear { scene.select = nil }
                    .onChange(of: state.revision) { _, _ in selected = nil; bundle = Resources(); secondBundle = Resources(); refresh(state); showDecision(state) }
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
                                case "decision": ScrollView { controls(store.state ?? state).padding() }.navigationTitle("Your decision")
                                case "players": playerDetails(state)
                                case "trade": tradePanel(state)
                                case "cards": cardsPanel(state)
                                case "history": List(Array(state.history.enumerated().reversed()), id: \.offset) { _, event in Text("\(state.players[event.player].name) · \(event.message)") }.navigationTitle("Expedition journal")
                                case "settings": SettingsView()
                                case "locations": locations(state)
                                default: RulesView()
                                }
                            }.toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { sheet = nil } } }
                        }.tint(Theme.gold).presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
                    }
                    .confirmationDialog("End your turn?", isPresented: $confirmEnd, titleVisibility: .visible) { Button("End turn") { store.send(.endTurn) } }
            }
        }
    }
    private func overlayMeasure(_ key: String) -> some View {
        GeometryReader { proxy in Color.clear.preference(key: BoardOverlayHeights.self, value: [key: proxy.size.height]) }
    }
    private func header(_ state: GameState) -> some View {
        HStack(spacing: 6) {
            Button { store.menu() } label: { Image(systemName: "pause.fill") }
                .accessibilityLabel("Save and return to menu")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(state.players.indices, id: \.self) { p in
                        Button { sheet = "players" } label: {
                            HStack(spacing: 5) {
                                Circle().fill(Theme.players[p]).frame(width: 8, height: 8)
                                Text(state.players[p].name).frame(maxWidth: 74)
                                Text("\(state.score(p, hidden: p == 0 || state.winner != nil)) VP").monospacedDigit()
                            }
                        }.accessibilityLabel("\(state.players[p].name), \(state.score(p, hidden: p == 0 || state.winner != nil)) victory points\(state.active == p ? ", current turn" : "")")
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(state.active == p ? Theme.players[p] : .clear))
                    }
                }
            }
            Menu {
                Button("Field guide") { sheet = "rules" }
                Button("Settings") { sheet = "settings" }
                Button("Journal") { sheet = "history" }
                Button("Players & awards") { sheet = "players" }
                Button("Reset camera") { scene.resetCamera() }
            } label: { Image(systemName: "ellipsis") }.accessibilityLabel("Game options")
        }.buttonStyle(CompactGameButton()).lineLimit(1).truncationMode(.tail)
    }
    private func playerDetails(_ state: GameState) -> some View {
        List(state.players.indices, id: \.self) { p in
            VStack(alignment: .leading, spacing: 6) {
                Text(state.players[p].name).font(.headline)
                Text("\(state.score(p, hidden: p == 0 || state.winner != nil)) VP · \(state.players[p].resources.total) resources · \(state.players[p].cards.count) development cards")
                if state.longestRoad == p { Text("Longest Road") }
                if state.largestArmy == p { Text("Largest Army") }
            }
        }.navigationTitle("Players & awards")
    }
    private func board(_ state: GameState) -> some View {
        SpriteView(scene: scene, options: [.allowsTransparency])
            .accessibilityIdentifier("gameBoard")
            .accessibilityLabel("Island game board. Use Locations for accessible placement choices.")
    }
    private func dock(_ state: GameState, landscape: Bool) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Button { scene.resetCamera() } label: { Image(systemName: "scope") }.accessibilityLabel("Reset board camera")
                if placement != nil && store.humanDecision { Button("Locations") { sheet = "locations" } }
                Text("Turn \(state.turn)").font(.caption.bold()).foregroundStyle(Theme.gold)
                Text(state.phase.label).font(.caption).truncationMode(.tail)
                Spacer(minLength: 0)
                if store.busy { ProgressView().tint(Theme.gold) }
                if !state.dice.isEmpty {
                    Text(state.dice.map { String($0) }.joined(separator: "+")).font(.subheadline.monospacedDigit().bold())
                        .accessibilityLabel("Dice: \(state.dice.reduce(0, +))")
                }
            }
            if landscape {
                HStack(spacing: 12) {
                    ResourceStrip(hand: state.players[0].resources, compact: true).frame(maxWidth: 230)
                    dockActions(state)
                }
            } else {
                ResourceStrip(hand: state.players[0].resources, compact: true)
                dockActions(state)
            }
        }.buttonStyle(CompactGameButton()).lineLimit(1).truncationMode(.tail)
            .padding(8).background(Theme.ocean.opacity(0.94), in: RoundedRectangle(cornerRadius: 12))
    }
    @ViewBuilder private func dockActions(_ state: GameState) -> some View {
            if state.winner != nil {
                Button("Results") { sheet = "decision" }
            } else if store.humanDecision {
                switch state.phase {
                case .setupSettlement, .setupRoad, .robber, .freeRoads, .preRoll, .actions:
                    VStack(spacing: 6) { humanControls(state) }
                default:
                    Button(state.phase == .trade ? "Review trade" : "Choose resources / player") { sheet = "decision" }
                        .accessibilityIdentifier("reviewDecision")
                }
            } else if state.broadcastTrade != nil {
                Button("Trade responses") { sheet = "decision" }
            }
    }
    private func showDecision(_ state: GameState) {
        let expanded: [Phase] = [.discard, .steal, .monopoly, .plenty, .trade, .gameOver]
        if expanded.contains(state.phase) && (store.humanDecision || state.winner != nil) {
            sheet = "decision"
        } else if sheet == "decision" && state.broadcastTrade == nil { sheet = nil }
    }
    private func controls(_ state: GameState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let winner = state.winner {
                victory(state, winner: winner)
            } else {
                HStack { Circle().fill(Theme.players[state.decisionPlayer]).frame(width: 8, height: 8); Text("\(state.players[state.decisionPlayer].name) · \(state.phase.label)").font(.subheadline.bold()); if store.busy { ProgressView().tint(Theme.gold) } }
                ResourceStrip(hand: state.players[0].resources)
                if let group = state.broadcastTrade { broadcastResponses(state, group) }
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

            selectionPanel()
            if state.phase == .freeRoads { Button("Finish roads") { store.send(.finishRoads) }.buttonStyle(CompactGameButton()) }
        case .preRoll:
            HStack { Button("Roll dice") { store.send(.roll) }.buttonStyle(CompactGameButton(primary: true)).accessibilityIdentifier("rollDice"); Button("Cards") { sheet = "cards" }.buttonStyle(CompactGameButton()) }
        case .actions:
            HStack(spacing: 6) {
                Menu("Build") {
                    Button("Road · Lumber + Brick") { placement = .road }.disabled(!legal.contains { if case .road = $0 { return true }; return false })
                    Button("Settlement · Lumber + Brick + Wool + Grain") { placement = .settlement }.disabled(!legal.contains { if case .settlement = $0 { return true }; return false })
                    Button("City · 3 Ore + 2 Grain") { placement = .city }.disabled(!legal.contains { if case .city = $0 { return true }; return false })
                    Button("Development · Ore + Wool + Grain") { store.send(.buyCard) }.disabled(!legal.contains(.buyCard))
                }.buttonStyle(CompactGameButton(primary: true))
                Button("Trade") { bundle = Resources(); secondBundle = Resources(); recipient = -1; sheet = "trade" }.buttonStyle(CompactGameButton())
                Button("Cards") { sheet = "cards" }.buttonStyle(CompactGameButton())
                Button { if store.preferences.confirmEnd { confirmEnd = true } else { store.send(.endTurn) } } label: { Image(systemName: "arrow.right") }.buttonStyle(CompactGameButton()).accessibilityLabel("End turn")
            }
            if placement != nil { selectionPanel() }
        case .discard:
            Text("Choose \(state.discards[0] ?? 0) cards to return (selected \(bundle.total)).").font(.subheadline)
            resourceSelection($bundle, limits: state.players[0].resources)
            Button("Return selected cards") { store.send(.discard(bundle)) }.buttonStyle(CompactGameButton(primary: true)).disabled(bundle.total != state.discards[0])
        case .steal:
            ForEach(state.victims(), id: \.self) { p in Button("Take a random card from \(state.players[p].name)") { store.send(.steal(p)) }.buttonStyle(CompactGameButton(primary: true)) }
        case .monopoly:
            ForEach(Resource.allCases, id: \.self) { r in Button("Collect \(r.name)") { store.send(.monopoly(r)) }.buttonStyle(CompactGameButton()) }
        case .plenty:
            Text("Choose \(min(2, state.bank.total)) bank cards (selected \(bundle.total)).").font(.subheadline)
            resourceSelection($bundle, limits: state.bank)
            Button("Collect cards") { store.send(.plenty(bundle)) }.buttonStyle(CompactGameButton(primary: true)).disabled(bundle.total != min(2, state.bank.total))
        case .trade:
            if let offer = state.trade, state.decisionPlayer == 0 {
                Text("\(state.players[offer.proposer].name) offers \(offer.give.description) for your \(offer.take.description).").font(.subheadline)
                HStack { Button("Accept") { store.send(.respond(accept: true)) }.disabled(!state.legalActions(for: 0).contains(.respond(accept: true))).accessibilityIdentifier("acceptTrade"); Button("Decline") { store.send(.respond(accept: false)) } }.buttonStyle(CompactGameButton(primary: true))
                let missing = offer.take.missing(from: state.players[0].resources)
                if missing.total > 0 { Text("Missing: \(missing.description)").foregroundStyle(.secondary).accessibilityIdentifier("tradeMissing") }
                if !state.players[offer.proposer].resources.contains(offer.give) { Text("The proposer no longer has the offered resources.").foregroundStyle(.secondary) }
                if offer.counters < 2 {
                    DisclosureGroup("Counteroffer") {
                        Text("You give"); resourceSelection($bundle, limits: state.players[0].resources)
                        Text("You request"); resourceSelection($secondBundle, limits: Resources(19, 19, 19, 19, 19))
                        Button("Send counteroffer") { store.send(.counter(give: bundle, take: secondBundle)) }.buttonStyle(CompactGameButton()).disabled(!validExchange || !state.players[0].resources.contains(bundle))
                    }
                }
            }
        case .gameOver: EmptyView()
        }
    }
    private func broadcastResponses(_ state: GameState, _ group: BroadcastTrade) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(group.complete ? "Choose one trade" : "Collecting replies").font(.headline)
            Text("Only the chosen trade will exchange resources. All other responses close immediately.").font(.caption)
            ForEach(group.recipients, id: \.self) { player in
                if let response = group.responses.first(where: { $0.player == player }) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(state.players[player].name): \(response.reply.rawValue.capitalized)").bold()
                        if response.reply != .declined {
                            let giving = response.offer.proposer == group.proposer ? response.offer.give : response.offer.take
                            let receiving = response.offer.proposer == group.proposer ? response.offer.take : response.offer.give
                            Text("Give \(giving.description) · Receive \(receiving.description)")
                            let missing = giving.missing(from: state.players[group.proposer].resources)
                            if missing.total > 0 { Text("Missing: \(missing.description)").foregroundStyle(.secondary) }
                            if group.complete && store.humanDecision {
                                Button("Trade with \(state.players[player].name)") { store.send(.chooseTrade(player: player)) }
                                    .buttonStyle(FrontierButton(primary: true))
                                    .disabled(!state.legalActions(for: 0).contains(.chooseTrade(player: player)))
                                    .accessibilityIdentifier("chooseTrade\(player)")
                            }
                        }
                    }
                } else { Text("\(state.players[player].name): Waiting") }
            }
            if group.complete && store.humanDecision {
                Button("Close without trading") { store.send(.cancelTrade) }.buttonStyle(FrontierButton())
            }
        }.accessibilityIdentifier("tradeResponses")
    }
    private var validExchange: Bool { bundle.total > 0 && secondBundle.total > 0 && Resource.allCases.allSatisfy { bundle[$0] == 0 || secondBundle[$0] == 0 } }
    private func selectionPanel() -> some View {
        HStack {
            Text(selected.map(actionName) ?? "Select a \(placement?.rawValue ?? "location")").font(.caption)
            Spacer()
            Button("Cancel") { selected = nil; if store.state?.phase == .actions { placement = nil } }.buttonStyle(CompactGameButton())
            Button("Confirm") { if let selected { store.send(selected); self.selected = nil; if store.state?.phase == .actions { placement = nil } } }.buttonStyle(CompactGameButton(primary: true)).disabled(selected == nil)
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
            Section("Negotiate with rivals") {
                Picker("Rival", selection: $recipient) { Text("All").tag(-1); ForEach(1..<state.players.count, id: \.self) { Text(state.players[$0].name).tag($0) } }.pickerStyle(.menu).accessibilityIdentifier("tradeRecipient")
                Text("All collects replies before you choose one exchange. No resources move until you choose.").font(.caption)
                Text("You give").font(.headline); resourceSelection($bundle, limits: state.players[0].resources)
                Text("You request").font(.headline); resourceSelection($secondBundle, limits: Resources(19, 19, 19, 19, 19))
                Button("Propose trade") { let offer: GameAction = recipient == -1 ? .offerAll(give: bundle, take: secondBundle) : .offer(to: recipient, give: bundle, take: secondBundle); sheet = nil; store.send(offer) }.disabled(!validExchange || !state.players[0].resources.contains(bundle) || state.offersThisTurn >= 8)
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
            if store.preferences.hints {
                Text(state.phase == .robber ? "Select another terrain. The robber blocks production and may let you take a card." : "Tap a glowing board location or choose one below, then confirm your choice.")
            }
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

private struct BoardOverlayHeights: PreferenceKey {
    static var defaultValue: [String: CGFloat] { [:] }
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

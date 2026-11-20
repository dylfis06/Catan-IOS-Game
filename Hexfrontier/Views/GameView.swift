import SwiftUI
import SpriteKit
import HexfrontierCore

struct GameView: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var scene = BoardScene(size: CGSize(width: 700, height: 600))
    @State private var placement: Placement?
    @State private var placementDismissed = false
    @State private var selected: GameAction?
    @State private var sheet: String?
    @State private var lastAutoDecision: String?
    @State private var editingCounter = false
    @State private var confirmEnd = false
    @State private var bundle = Resources()
    @State private var secondBundle = Resources()
    @State private var recipient = -1
    @State private var give = Resource.lumber
    @State private var take = Resource.ore
    var body: some View {
        GeometryReader { geometry in
            if let state = store.displayState {
                gameSurface(state, landscape: geometry.size.width > geometry.size.height)
                    .onPreferenceChange(BoardOverlayHeights.self) { heights in
                        scene.setOverlayInsets(top: heights["top"] ?? 64, bottom: heights["bottom"] ?? 0)
                    }
                    .onAppear { preparePlacement(state); refresh(state); showDecision(state) }
                    .onDisappear { scene.stopPlacement(); scene.select = nil }
                    .onChange(of: state.revision) { _, _ in confirmEnd = false; selected = nil; placementDismissed = false; bundle = Resources(); secondBundle = Resources(); preparePlacement(state); refresh(state); showDecision(state) }
                    .onChange(of: store.presentedRevision) { _, _ in refresh(state) }
                    .onChange(of: store.presenting) { _, presenting in if !presenting { preparePlacement(state); showDecision(state) }; refresh(state) }
                    .onChange(of: sheet) { _, _ in confirmEnd = false }
                    .onChange(of: selected) { _, value in scene.selectPlacement(value) }
                    .onChange(of: placement) { _, _ in refresh(state) }
                    .onChange(of: store.preferences.speed) { _, _ in refresh(state) }
                    .onChange(of: store.preferences.highContrast) { _, _ in refresh(state) }
                    .onChange(of: store.preferences.showLabels) { _, _ in refresh(state) }
                    .onChange(of: store.preferences.reducedMotion) { _, _ in refresh(state) }
                    .onChange(of: store.preferences.zoomSensitivity) { _, _ in refresh(state) }
                    .onChange(of: reduceMotion) { _, _ in refresh(state) }
                    .sheet(isPresented: Binding(get: { sheet != nil }, set: { if !$0 { closeSheet() } })) {
                        NavigationStack {
                            Group {
                                switch sheet {
                                case "decision":
                                    if let current = store.displayState, current.phase == .trade,
                                       current.decisionPlayer == 0, let offer = current.trade {
                                        incomingTrade(current, offer: offer)
                                    } else {
                                        ScrollView { controls(store.displayState ?? state).padding() }.navigationTitle("Your decision")
                                    }
                                case "players": playerDetails(state)
                                case "ports": portDetails(state)
                                case "trade": tradePanel(state)
                                case "cards": cardsPanel(state)
                                case "build": buildPanel(state)
                                case "history": List(Array(state.history.enumerated().reversed()), id: \.offset) { _, event in Text("\(state.players[event.player].name) · \(event.message)") }.navigationTitle("Expedition journal")
                                case "settings": SettingsView()
                                case "locations": locations(state)
                                default: RulesView()
                                }
                            }.toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { closeSheet() } } }
                        }.tint(Theme.gold).presentationDetents(sheet == "decision" ? [.large] : [.medium, .large]).presentationDragIndicator(.visible)
                    }
            }
        }
    }
    @ViewBuilder private func gameSurface(_ state: GameState, landscape: Bool) -> some View {
        if landscape {
            HStack(spacing: 4) {
                board(state).overlay(alignment: .top) { header(state).padding(8).background(overlayMeasure("top")) }
                ScrollView { VStack(spacing: 6) { turnBanner(state); dock(state, landscape: false) } }
                    .frame(width: 244)
            }
        } else {
            board(state)
                .overlay(alignment: .top) { VStack(spacing: 4) { header(state); turnBanner(state) }.padding(8).background(overlayMeasure("top")) }
                .overlay(alignment: .bottom) { dock(state, landscape: false).padding(8).background(overlayMeasure("bottom")) }
        }
    }
    private func turnBanner(_ state: GameState) -> some View {
        HStack(spacing: 6) {
            Circle().fill(Theme.players[store.announcedPlayer]).frame(width: 9, height: 9)
            Text(store.announcement.isEmpty ? (state.active == 0 ? "Your Turn" : "\(state.players[state.active].name)'s Turn") : store.announcement)
                .font(.caption.bold()).lineLimit(1).truncationMode(.tail)
                .accessibilityIdentifier("turnAnnouncement").accessibilityAddTraits(.updatesFrequently)
            if store.diceRolling {
                TimelineView(.animation(minimumInterval: 0.09, paused: reduceMotion || store.preferences.reducedMotion)) { context in
                    let face = Int(context.date.timeIntervalSinceReferenceDate * 10) % 6 + 1
                    HStack(spacing: 3) { Image(systemName: "die.face.\(face).fill"); Image(systemName: "die.face.\((face + 2) % 6 + 1).fill") }.accessibilityLabel("Dice rolling")
                }
            }
        }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel.opacity(0.96), in: RoundedRectangle(cornerRadius: 12))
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
                                Label("\(state.players[p].resources.total)", systemImage: "rectangle.on.rectangle").font(.caption).monospacedDigit()
                            }
                        }.accessibilityLabel("\(state.players[p].name), \(state.score(p, hidden: p == 0 || state.winner != nil)) victory points, \(state.players[p].resources.total) resource cards\(state.active == p ? ", current turn" : "")")
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(state.active == p ? Theme.players[p] : .clear))
                    }
                }
            }
            Menu {
                Button("Field guide") { sheet = "rules" }
                Button("Settings") { sheet = "settings" }
                Button("Journal") { sheet = "history" }
                Button("Players & awards") { sheet = "players" }; Button("Ports") { sheet = "ports" }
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
    private func portDetails(_ state: GameState) -> some View {
        List(Array(state.board.ports.enumerated()), id: \.offset) { _, port in
            let edge = state.board.edges[port.edge]
            HStack {
                if let r = port.resource { ResourceIcon(resource: r); Text("Two \(r.name.lowercased()) for one resource") }
                else { Text("Three of one resource for one resource") }
            }.accessibilityElement(children: .combine)
            Text("Coastal intersections \(edge.a + 1) and \(edge.b + 1)").font(.caption)
        }.navigationTitle("Ports")
    }
    private func board(_ state: GameState) -> some View {
        SpriteView(scene: scene, options: [.allowsTransparency])
            .accessibilityIdentifier("gameBoard")
            .accessibilityLabel("Island game board. Use Locations for placement choices and Ports in Game options for accessible port rates.")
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
                    Text(state.dice.map { String($0) }.joined(separator: "+") + "=\(state.dice.reduce(0, +))").font(.subheadline.monospacedDigit().bold())
                        .accessibilityLabel("Dice: \(state.dice.reduce(0, +))")
                }
            }
            if landscape {
                HStack(spacing: 12) {
                    ResourceStrip(hand: state.players[0].resources, compact: true, delta: store.ownDelta, speed: store.preferences.speed, reducedMotion: reduceMotion || store.preferences.reducedMotion).frame(maxWidth: 230)
                    dockActions(state)
                }
            } else {
                ResourceStrip(hand: state.players[0].resources, compact: true, delta: store.ownDelta, speed: store.preferences.speed, reducedMotion: reduceMotion || store.preferences.reducedMotion)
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
                    VStack(spacing: 6) { humanControls(state) }.disabled(!store.inputEnabled)
                default:
                    Button(state.phase == .trade ? "Review trade" : "Choose resources / player") { sheet = "decision" }
                        .accessibilityIdentifier("reviewDecision")
                }
            } else if state.broadcastTrade != nil {
                Button("Trade responses") { sheet = "decision" }
            }
    }
    private func decisionKey(_ state: GameState) -> String {
        "\(state.phase.rawValue):\(state.revision):\(state.decisionPlayer)"
    }
    private func closeSheet() {
        if sheet == "decision", let state = store.displayState { lastAutoDecision = decisionKey(state) }
        sheet = nil; editingCounter = false
        bundle = Resources(); secondBundle = Resources()
    }
    private func showDecision(_ state: GameState) {
        guard !store.presenting else { return }
        let expanded: [Phase] = [.discard, .steal, .monopoly, .plenty, .trade, .gameOver]
        if expanded.contains(state.phase) && (store.humanDecision || state.winner != nil) {
            let key = decisionKey(state)
            if key != lastAutoDecision {
                lastAutoDecision = key; editingCounter = false; sheet = "decision"
            }
        } else if sheet == "decision" && state.broadcastTrade == nil { closeSheet() }
    }
    private func incomingTrade(_ state: GameState, offer: TradeOffer) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Offer from \(state.players[offer.proposer].name)").font(.headline)
                TradeSummary(offer: offer, viewer: 0)
                let missing = offer.take.missing(from: state.players[0].resources)
                if missing.total > 0 { Text("Missing: \(missing.description)").foregroundStyle(.secondary).accessibilityIdentifier("tradeMissing") }
                if !state.players[offer.proposer].resources.contains(offer.give) { Text("The proposer no longer has the offered resources.") }
                if editingCounter {
                    Text("You Give").bold(); resourceSelection($bundle, limits: state.players[0].resources, sign: -1)
                    Text("You Receive").bold(); resourceSelection($secondBundle, limits: nil, sign: 1)
                }
            }.padding()
        }.navigationTitle(editingCounter ? "Counteroffer" : "Incoming trade")
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    HStack {
                        Button("Accept") { respondToTrade(.respond(accept: true), state: state, offer: offer) }
                            .disabled(!state.legalActions(for: 0).contains(.respond(accept: true))).accessibilityIdentifier("acceptTrade")
                        Button("Decline") { respondToTrade(.respond(accept: false), state: state, offer: offer) }
                        if offer.counters < 2 { Button(editingCounter ? "Back" : "Counteroffer") { editingCounter.toggle() } }
                    }
                    if editingCounter {
                        Button("Send counteroffer") { respondToTrade(.counter(give: bundle, take: secondBundle), state: state, offer: offer) }
                            .disabled(!validExchange || !state.players[0].resources.contains(bundle))
                    }
                }.buttonStyle(CompactGameButton()).padding(8).frame(maxWidth: .infinity)
                    .background(Theme.ocean).disabled(!store.inputEnabled)
            }
    }
    private func respondToTrade(_ action: GameAction, state: GameState, offer: TradeOffer) {
        store.send(action, expectedRevision: state.revision, tradeID: offer.id)
        if store.state?.revision != state.revision { closeSheet() }
    }
    private func controls(_ state: GameState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let winner = state.winner {
                victory(state, winner: winner)
            } else {
                HStack { Circle().fill(Theme.players[state.decisionPlayer]).frame(width: 8, height: 8); Text("\(state.players[state.decisionPlayer].name) · \(state.phase.label)").font(.subheadline.bold()); if store.busy { ProgressView().tint(Theme.gold) } }
                ResourceStrip(hand: state.players[0].resources)
                if let group = state.broadcastTrade { broadcastResponses(state, group) }
                if store.humanDecision { humanControls(state).disabled(!store.inputEnabled) }
                else { Text("Your rivals are considering their next move.").font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
    @ViewBuilder private func humanControls(_ state: GameState) -> some View {
        let legal = state.legalActions(for: 0)
        switch state.phase {
        case .setupSettlement, .setupRoad, .robber, .freeRoads:

            if placement != nil { selectionPanel() }
            else { Button("Choose placement") { placementDismissed = false; preparePlacement(state); refresh(state) }.buttonStyle(CompactGameButton(primary: true)).accessibilityIdentifier("resumePlacement") }
            if state.phase == .freeRoads { Button("Finish roads") { store.send(.finishRoads) }.buttonStyle(CompactGameButton()) }
        case .preRoll:
            HStack { Button("Roll dice") { store.send(.roll) }.buttonStyle(CompactGameButton(primary: true)).accessibilityIdentifier("rollDice"); Button("Cards") { sheet = "cards" }.buttonStyle(CompactGameButton()) }
        case .actions:
            HStack(spacing: 6) {
                Button("Build") { sheet = "build" }.buttonStyle(CompactGameButton(primary: true))
                Button("Trade") { bundle = Resources(); secondBundle = Resources(); recipient = -1; sheet = "trade" }.buttonStyle(CompactGameButton())
                Button("Cards") { sheet = "cards" }.buttonStyle(CompactGameButton())

            }
            Button {
                if confirmEnd { confirmEnd = false; store.send(.endTurn) }
                else { confirmEnd = true }
            } label: { Text(confirmEnd ? "Are you sure?" : "End Turn").frame(width: 140).lineLimit(1) }
                .buttonStyle(CompactGameButton(danger: confirmEnd)).accessibilityIdentifier("endTurn")
                .accessibilityLabel(confirmEnd ? "Are you sure?" : "End turn")
                .disabled(!legal.contains(.endTurn) || !store.inputEnabled)
                .animation(reduceMotion || store.preferences.reducedMotion ? nil : .easeInOut(duration: 0.18), value: confirmEnd)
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
            Text("Choose 2 resources (selected \(bundle.total)).").font(.subheadline)
            resourceSelection($bundle, limits: Resources(2, 2, 2, 2, 2))
            Button("Collect cards") { store.send(.plenty(bundle)) }.buttonStyle(CompactGameButton(primary: true)).disabled(bundle.total != 2)
        case .trade: EmptyView()
        case .gameOver: EmptyView()
        }
    }
    private func broadcastResponses(_ state: GameState, _ group: BroadcastTrade) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(group.complete ? "Choose one trade" : "Collecting replies").font(.headline)
            TradeSummary(offer: TradeOffer(proposer: group.proposer, responder: group.recipients[0], give: group.give, take: group.take, id: group.id), viewer: 0)
            Text("Choose one response. No cards move until you choose.").font(.caption)
            ForEach(group.recipients, id: \.self) { player in
                if let response = group.responses.first(where: { $0.player == player }) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(state.players[player].name): \(response.reply.rawValue.capitalized)").bold()
                        if response.reply != .declined {
                            let giving = response.offer.proposer == group.proposer ? response.offer.give : response.offer.take
                            if response.reply == .countered { TradeSummary(offer: response.offer, viewer: 0) }
                            let missing = giving.missing(from: state.players[group.proposer].resources)
                            if missing.total > 0 { Text("Missing: \(missing.description)").foregroundStyle(.secondary) }
                            if group.complete && store.humanDecision {
                                Button("Trade with \(state.players[player].name)") { store.send(.chooseTrade(player: player), expectedRevision: state.revision, tradeID: group.id) }
                                    .buttonStyle(FrontierButton(primary: true))
                                    .disabled(!state.legalActions(for: 0).contains(.chooseTrade(player: player)))
                                    .accessibilityIdentifier("chooseTrade\(player)")
                            }
                        }
                    }
                } else { Text("\(state.players[player].name): Waiting") }
            }
            if group.complete && store.humanDecision {
                Button("Close without trading") { store.send(.cancelTrade, expectedRevision: state.revision, tradeID: group.id) }.buttonStyle(FrontierButton())
            }
        }.accessibilityIdentifier("tradeResponses").disabled(!store.inputEnabled)
    }
    private var validExchange: Bool { bundle.isValid && secondBundle.isValid && ((store.state?.players[0].resources ?? Resources()) - bundle + secondBundle).isValid && bundle.total > 0 && secondBundle.total > 0 && Resource.allCases.allSatisfy { bundle[$0] == 0 || secondBundle[$0] == 0 } }
    private func selectionPanel() -> some View {
        HStack {
            Text(selected.map(actionName) ?? "Select a \(placement?.rawValue ?? "location")").font(.caption)
            Spacer()
            Button("Cancel") { selected = nil; placement = nil; placementDismissed = true; scene.stopPlacement() }.buttonStyle(CompactGameButton())
            Button("Confirm") {
                if let selected, let state = store.state {
                    let revision = state.revision
                    store.send(selected, expectedRevision: revision)
                    if store.state?.revision != revision { self.selected = nil; placement = nil; scene.stopPlacement() }
                }
            }.buttonStyle(CompactGameButton(primary: true)).disabled(selected == nil || !store.inputEnabled).accessibilityIdentifier("confirmPlacement")
        }
    }
    private func resourceSelection(_ value: Binding<Resources>, limits: Resources?, sign: Int = 0) -> some View {
        VStack(spacing: 2) {
            ForEach(Resource.allCases, id: \.self) { r in
                if sign != 0 {
                    TradeQuantityRow(resource: r, current: store.state?.players[0].resources[r] ?? 0, incoming: sign > 0,
                        quantity: Binding(get: { value.wrappedValue[r] }, set: { value.wrappedValue[r] = $0 }))
                } else {
                Stepper(value: Binding(get: { value.wrappedValue[r] }, set: { value.wrappedValue[r] = $0 }), in: 0...max(0, limits?[r] ?? max(99, value.wrappedValue[r] + 1))) {
                    HStack(spacing: 6) {
                        ResourceIcon(resource: r, size: 26)
                        Text(r.name).lineLimit(1)
                        Text("\(sign > 0 ? "+" : sign < 0 ? "−" : "")\(value.wrappedValue[r])")
                            .monospacedDigit().foregroundStyle(sign > 0 ? Color.green : sign < 0 ? Color.red : Color.primary)
                    }.font(.caption).accessibilityLabel("\(r.name), \(sign < 0 ? "give" : "receive") \(value.wrappedValue[r])")
                }.frame(minHeight: 40)
                }
            }
        }
    }
    private func tradePanel(_ state: GameState) -> some View {
        Form {
            Section("Bank & ports") {
                Picker("Give", selection: $give) { ForEach(Resource.allCases, id: \.self) { Text("\($0.name) (\(state.ratio(0, resource: $0)):1)").tag($0) } }
                Picker("Receive", selection: $take) { ForEach(Resource.allCases, id: \.self) { Text($0.name).tag($0) } }
                HStack {
                    VStack(alignment: .leading) { Text("You Give"); ResourceIcon(resource: give); InventoryEquation(projection: InventoryProjection(current: state.players[0].resources[give], give: state.ratio(0, resource: give)), incoming: false) }
                    Spacer()
                    VStack(alignment: .leading) { Text("You Receive"); ResourceIcon(resource: take); InventoryEquation(projection: InventoryProjection(current: state.players[0].resources[take], receive: 1), incoming: true) }
                }.font(.caption).lineLimit(1)
                Button("Exchange with bank") { store.send(.bank(give: give, take: take)) }.disabled(!state.legalActions(for: 0).contains(.bank(give: give, take: take)))
            }
            Section("Negotiate with rivals") {
                Picker("Rival", selection: $recipient) { Text("All").tag(-1); ForEach(1..<state.players.count, id: \.self) { Text(state.players[$0].name).tag($0) } }.pickerStyle(.menu).accessibilityIdentifier("tradeRecipient")
                Text("All collects replies before you choose one exchange. No resources move until you choose.").font(.caption)
                Text("You Give").font(.headline); resourceSelection($bundle, limits: state.players[0].resources, sign: -1)
                Text("You Receive").font(.headline); resourceSelection($secondBundle, limits: nil, sign: 1)
                Button("Propose trade") { let offer: GameAction = recipient == -1 ? .offerAll(give: bundle, take: secondBundle) : .offer(to: recipient, give: bundle, take: secondBundle); sheet = nil; store.send(offer, expectedRevision: state.revision) }.disabled(!validExchange || !state.players[0].resources.contains(bundle) || state.offersThisTurn >= 8)
            }
        }.navigationTitle("Trading post").disabled(!store.inputEnabled)
    }
    private func buildPanel(_ state: GameState) -> some View {
        List {
            buildChoice("Road", cost: .road, legal: state.legalActions(for: 0).contains { if case .road = $0 { return true }; return false }) { selected = nil; placementDismissed = false; placement = .road }
            buildChoice("Settlement", cost: .settlement, legal: state.legalActions(for: 0).contains { if case .settlement = $0 { return true }; return false }) { selected = nil; placementDismissed = false; placement = .settlement }
            buildChoice("City", cost: .city, legal: state.legalActions(for: 0).contains { if case .city = $0 { return true }; return false }) { selected = nil; placementDismissed = false; placement = .city }
            buildChoice("Development card", cost: .development, legal: state.legalActions(for: 0).contains(.buyCard)) { store.send(.buyCard) }
        }.navigationTitle("Build").disabled(!store.inputEnabled)
    }
    private func buildChoice(_ title: String, cost: Resources, legal: Bool, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(title) { sheet = nil; action() }.disabled(!legal)
            ResourceCost(resources: cost)
        }.padding(.vertical, 4)
    }
    private func cardsPanel(_ state: GameState) -> some View {
        List {
            Section { ResourceCost(resources: .development); Text("Play one action card per turn. Newly purchased cards wait until your next turn. Victory points count immediately.") }
            ForEach(DevelopmentCard.allCases, id: \.self) { kind in
                let count = state.players[0].cards.filter { $0.kind == kind }.count
                if count > 0 {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(kind.name).font(.headline); Spacer(); Text("×\(count)")
                            if kind != .victoryPoint {
                                Button("Play") { sheet = nil; store.send(.play(kind)) }
                                    .disabled(!state.playableCards(0).contains(kind))
                                    .accessibilityIdentifier("play-" + kind.rawValue)
                            }
                        }
                        Text(kind.explanation).font(.subheadline).foregroundStyle(.secondary)
                            .lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("description-" + kind.rawValue)
                        if kind != .victoryPoint && !state.playableCards(0).contains(kind) {
                            Text(state.playedDevelopment ? "Already played a card this turn" :
                                state.players[0].cards.filter { $0.kind == kind }.allSatisfy { $0.boughtOnTurn >= state.turn } ?
                                "Purchased this turn" : "Unavailable in this phase")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(nil)
                        }
                    }.padding(.vertical, 6)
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
    private func preparePlacement(_ state: GameState) {
        guard !placementDismissed, store.inputEnabled else { return }
        switch state.phase {
        case .setupSettlement: placement = .settlement
        case .setupRoad, .freeRoads: placement = .road
        case .robber: placement = .robber
        case .actions: break
        default: placement = nil
        }
    }
    private func refresh(_ state: GameState) {
        if let selected, !state.legalActions(for: 0).contains(selected) { self.selected = nil }
        scene.select = { action in if store.inputEnabled { selected = action } }
        scene.update(state: state, placement: placement, selected: selected, inputEnabled: store.inputEnabled,
                     preferences: store.preferences, reduceMotion: reduceMotion, events: store.lastEvents)
    }
}

private struct BoardOverlayHeights: PreferenceKey {
    static var defaultValue: [String: CGFloat] { [:] }
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

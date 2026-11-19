import SwiftUI
import HexfrontierCore

struct ResourceIcon: View {
    let resource: Resource
    var size: CGFloat = 28
    var body: some View {
        Image(resource.assetName).resizable().scaledToFit().frame(width: size, height: size)
            .accessibilityLabel(resource.name)
            .accessibilityIdentifier(resource.assetName)
    }
}

struct TradeSummary: View {
    @EnvironmentObject var store: GameStore
    let offer: TradeOffer
    let viewer: Int
    var body: some View {
        let terms = TradePerspective(offer: offer, viewer: viewer)
        VStack(alignment: .leading, spacing: 10) {
            column("You Give", resources: terms.give, incoming: false)
            column("You Receive", resources: terms.receive, incoming: true)
        }.accessibilityIdentifier("tradeTerms-\(offer.id.map(String.init) ?? "legacy")")
    }
    private func column(_ title: String, resources: Resources, incoming: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.bold()).lineLimit(1)
            ForEach(Resource.allCases.filter { resources[$0] > 0 }, id: \.self) { resource in
                let current = store.state?.players[viewer].resources[resource] ?? 0
                let projection = InventoryProjection(current: current, give: incoming ? 0 : resources[resource], receive: incoming ? resources[resource] : 0)
                HStack(spacing: 6) {
                    ResourceIcon(resource: resource, size: 24)
                    Text(resource.name).lineLimit(1)
                    Spacer(minLength: 4)
                    InventoryEquation(projection: projection, incoming: incoming)
                }.font(.caption).accessibilityElement(children: .combine)
                    .accessibilityLabel("\(title), \(resource.name), \(projection.equation)")
            }
        }
    }
}

struct InventoryEquation: View {
    let projection: InventoryProjection
    let incoming: Bool
    var body: some View {
        Text(projection.equation).font(.system(.caption, design: .monospaced)).bold().lineLimit(1)
            .foregroundStyle(projection.give == 0 && projection.receive == 0 ? Color.primary : incoming ? Color.green : Color.red)
            .accessibilityLabel(projection.equation)
    }
}

struct TradeQuantityRow: View {
    let resource: Resource
    let current: Int
    let incoming: Bool
    @Binding var quantity: Int
    private var limit: Int { incoming ? max(0, Int.max - 1 - current) : max(0, current) }
    private var projection: InventoryProjection {
        InventoryProjection(current: current, give: incoming ? 0 : quantity, receive: incoming ? quantity : 0)
    }
    private var prefix: String { "\(incoming ? "receive" : "give")-\(resource.assetName)" }
    private var identity: some View {
        HStack(spacing: 5) { ResourceIcon(resource: resource, size: 24); Text(resource.name).font(.caption).lineLimit(1) }
    }
    private var equation: some View {
        InventoryEquation(projection: projection, incoming: incoming).accessibilityIdentifier("equation-" + prefix)
    }
    private var controls: some View {
        HStack(spacing: 0) {
            Button { quantity = InventoryProjection.adjusted(quantity, increment: false, limit: limit) } label: { Image(systemName: "minus") }
                .disabled(quantity <= 0).accessibilityLabel("Decrease \(resource.name) \(incoming ? "received" : "given")").accessibilityIdentifier("minus-" + prefix)
            Button { quantity = InventoryProjection.adjusted(quantity, increment: true, limit: limit) } label: { Image(systemName: "plus") }
                .disabled(quantity >= limit).accessibilityLabel("Increase \(resource.name) \(incoming ? "received" : "given")").accessibilityIdentifier("plus-" + prefix)
        }.buttonStyle(CompactGameButton())
    }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { identity; equation; controls }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 2) {
                HStack { identity; Spacer(); controls }
                equation
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PlaybackSpeedPicker: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Bot playback: \(store.preferences.speed.label)")
                .accessibilityIdentifier("playbackSpeedLabel")
            Slider(value: Binding(get: { Double(store.preferences.speed.rawValue) }, set: {
                store.preferences.speed = PlaybackSpeed(rawValue: Int($0.rounded())) ?? .normal
            }), in: 0...3, step: 1)
                .accessibilityLabel("Bot playback speed").accessibilityValue(store.preferences.speed.label)
                .accessibilityIdentifier("playbackSpeed")
            HStack {
                ForEach(PlaybackSpeed.allCases, id: \.rawValue) { speed in
                    Text(speed.label).font(.caption).lineLimit(1).frame(maxWidth: .infinity)
                }
            }
        }
    }
}

struct ResourceCost: View {
    let resources: Resources
    var sign = 0
    var body: some View {
        HStack(spacing: 10) {
            ForEach(Resource.allCases.filter { resources[$0] > 0 }, id: \.self) { r in
                HStack(spacing: 3) { ResourceIcon(resource: r, size: 24); Text("\(sign < 0 ? "−" : sign > 0 ? "+" : "")\(resources[r])").monospacedDigit().foregroundStyle(sign < 0 ? Color.red : sign > 0 ? Color.green : Color.primary) }
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(sign < 0 ? "Give" : sign > 0 ? "Receive" : "Cost") \(resources[r]) \(r.name)")
            }
        }.font(.subheadline).lineLimit(1)
    }
}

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
    let offer: TradeOffer
    let viewer: Int
    var body: some View {
        let terms = TradePerspective(offer: offer, viewer: viewer)
        HStack(alignment: .top, spacing: 12) {
            column("You Give", resources: terms.give, incoming: false)
            column("You Receive", resources: terms.receive, incoming: true)
        }.accessibilityIdentifier("tradeTerms-\(offer.id.map(String.init) ?? "legacy")")
    }
    private func column(_ title: String, resources: Resources, incoming: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.bold()).lineLimit(1)
            ForEach(Resource.allCases.filter { resources[$0] > 0 }, id: \.self) { resource in
                HStack(spacing: 4) {
                    ResourceIcon(resource: resource, size: 24)
                    Text(resource.name).lineLimit(1)
                    Spacer(minLength: 0)
                    Text("\(incoming ? "+" : "−")\(resources[resource])").monospacedDigit().bold().lineLimit(1)
                        .foregroundStyle(incoming ? Color.green : Color.red)
                }.font(.caption).accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(incoming ? "Receive" : "Give") \(resources[resource]) \(resource.name)")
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

import SwiftUI
import HexfrontierCore

enum Theme {
    static let ocean = Color(red: 0.035, green: 0.12, blue: 0.17)
    static let panel = Color(red: 0.08, green: 0.19, blue: 0.23)
    static let gold = Color(red: 0.91, green: 0.72, blue: 0.39)
    static let parchment = Color(red: 0.97, green: 0.91, blue: 0.77)
    static let palette: [Color] = [.init(red: 0.92, green: 0.39, blue: 0.27), .init(red: 0.26, green: 0.65, blue: 0.93), .init(red: 0.97, green: 0.72, blue: 0.25), .init(red: 0.84, green: 0.76, blue: 0.94)]
    static var players: [Color] {
        let offset = max(0, UserDefaults.standard.integer(forKey: "playerColorOffset")) % palette.count
        return (0..<palette.count).map { palette[($0 + offset) % palette.count] }
    }
    static let resources: [Color] = [.init(red: 0.26, green: 0.54, blue: 0.37), .init(red: 0.77, green: 0.39, blue: 0.25), .init(red: 0.57, green: 0.72, blue: 0.38), .init(red: 0.89, green: 0.69, blue: 0.27), .init(red: 0.52, green: 0.59, blue: 0.68)]
}
struct FrontierButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(.subheadline, design: .rounded, weight: .semibold))
            .padding(.horizontal, 16).frame(minHeight: 44)
            .foregroundStyle(isEnabled ? (primary ? Theme.ocean : Theme.parchment) : Color.gray)
            .background(isEnabled ? (primary ? Theme.gold : Theme.panel) : Color.gray.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.gold.opacity(primary ? 0 : 0.22)))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
struct CompactGameButton: ButtonStyle {
    var danger = false
    @Environment(\.isEnabled) private var isEnabled
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(.subheadline, design: .rounded, weight: .semibold))
            .lineLimit(1).truncationMode(.tail)
            .padding(.horizontal, 10).frame(minWidth: 44, minHeight: 44)
            .foregroundStyle(isEnabled ? (primary ? Theme.ocean : Theme.parchment) : Color.gray)
            .background(isEnabled ? (danger ? Color.red : primary ? Theme.gold : Theme.panel.opacity(0.96)) : Color.gray.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.gold.opacity(isEnabled ? 0.2 : 0)))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
extension View {
    func frontierPanel() -> some View {
        padding(14).background(Theme.panel.opacity(0.95), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.gold.opacity(0.18)))
    }
}
struct ResourceStrip: View {
    let hand: Resources
    var compact = false
    var delta = Resources()
    var speed = PlaybackSpeed.normal
    var reducedMotion = false
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Resource.allCases, id: \.self) { r in
                if compact {
                    VStack(spacing: 2) {
                        Text(delta[r] == 0 ? " " : "\(delta[r] > 0 ? "+" : "−")\(abs(delta[r]))")
                            .font(.caption.bold()).monospacedDigit().foregroundStyle(delta[r] > 0 ? Color.green : Color.red)
                            .frame(height: 18).lineLimit(1)
                            .contentTransition(.numericText())
                            .accessibilityIdentifier("delta-\(r.assetName)")
                        HStack(spacing: 3) {
                            ResourceIcon(resource: r, size: 24)
                            Text("\(hand[r])").monospacedDigit().bold().contentTransition(.numericText())
                        }
                    }.animation(reducedMotion || speed == .instant ? nil : .easeOut(duration: speed.buildingDuration), value: delta[r])
                        .font(.subheadline).lineLimit(1).frame(maxWidth: .infinity, minHeight: 50)
                        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityElement(children: .ignore).accessibilityLabel("\(hand[r]) \(r.name)\(delta[r] == 0 ? "" : ", change \(delta[r] > 0 ? "+" : "")\(delta[r])")").accessibilityIdentifier("hand-\(r.assetName)")
                } else { VStack(spacing: 3) {
                    ResourceIcon(resource: r, size: 32)
                    Text("\(hand[r])").font(.system(.title3, design: .rounded, weight: .bold)).contentTransition(.numericText())
                    Text(r.name).font(.caption2)
                }.frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(hand[r]) \(r.name)\(delta[r] == 0 ? "" : ", change \(delta[r] > 0 ? "+" : "")\(delta[r])")").accessibilityIdentifier("hand-\(r.assetName)")
                }
            }
        }
    }
}

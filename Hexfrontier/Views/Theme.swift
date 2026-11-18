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
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(.subheadline, design: .rounded, weight: .semibold))
            .padding(.horizontal, 16).frame(minHeight: 44)
            .foregroundStyle(primary ? Theme.ocean : Theme.parchment)
            .background(primary ? Theme.gold : Theme.panel, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.gold.opacity(primary ? 0 : 0.22)))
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
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Resource.allCases, id: \.self) { r in
                VStack(spacing: 3) {
                    Image(systemName: r.symbol).font(.title3).foregroundStyle(Theme.resources[r.rawValue])
                    Text("\(hand[r])").font(.system(.title3, design: .rounded, weight: .bold)).contentTransition(.numericText())
                    Text(r.name).font(.caption2)
                }.frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(hand[r]) \(r.name)")
            }
        }
    }
}

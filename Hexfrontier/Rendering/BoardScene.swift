import SpriteKit
import SwiftUI
import HexfrontierCore

typealias Placement = PlacementKind

/// All selectable coordinates come from the engine graph. Artwork is original procedural vector art.
@MainActor final class BoardScene: SKScene {
    private let world = SKNode()
    private let boardCamera = SKCameraNode()
    private var state: GameState?
    private var placement: Placement?
    private var legal: [GameAction] = []
    private let placementLayer = SKNode()
    private var placementNodes: [PlacementTarget: SKShapeNode] = [:]
    private var preview = PlacementPreview(legal: [], kind: nil, selected: nil)
    private var placementReducedMotion = false
    private var terrainTextures: [String: SKTexture] = [:]
    private var touchStart: CGPoint?
    private var lastPoint: CGPoint?
    private var pinchDistance: CGFloat?
    private var dragged = false
    private var renderedRevision: Int?
    private var renderedPreferences: Preferences?
    private var renderedReducedMotion = false
    private var seenEvents: Set<String> = []
    private var cameraAdjusted = false
    private var fittedScale: CGFloat { max(660 / max(size.width, 1), 590 / max(size.height - topInset - bottomInset, 100)) }
    var select: ((GameAction) -> Void)?
    var zoomSensitivity: CGFloat = 1
    private let unit: CGFloat = 53
    override init(size: CGSize) {
        super.init(size: size); scaleMode = .resizeFill; backgroundColor = UIColor(Theme.ocean)
        addChild(world); addChild(boardCamera); camera = boardCamera
    }
    required init?(coder: NSCoder) { fatalError("Use init(size:)") }
    override func didChangeSize(_ oldSize: CGSize) { if !cameraAdjusted { resetCamera() } }
    private var topInset: CGFloat = 64
    private var bottomInset: CGFloat = 150
    func setOverlayInsets(top: CGFloat, bottom: CGFloat) {
        guard abs(topInset - top) > 1 || abs(bottomInset - bottom) > 1 else { return }
        topInset = top; bottomInset = bottom; if !cameraAdjusted { resetCamera() }
    }
    func resetCamera() {
        cameraAdjusted = false
        let scale = fittedScale
        boardCamera.setScale(scale)
        boardCamera.position = CGPoint(x: 0, y: (topInset - bottomInset) * scale / 2)
        updateScreenDetails()
    }
    private func updateScreenDetails() {
        for node in world.children {
            if node.name == "port-label" { node.setScale(max(1, min(2, boardCamera.xScale * 0.8))) }
            if node.name == "production-token", let glow = node as? SKShapeNode { glow.lineWidth = max(3, 2 * boardCamera.xScale) }
        }
    }
    func point(_ vertex: Vertex) -> CGPoint { CGPoint(x: CGFloat(vertex.x) * sqrt(3) / 2 * unit, y: CGFloat(vertex.y) / 2 * unit) }
    func center(_ tile: HexTile) -> CGPoint { CGPoint(x: CGFloat(2 * tile.coordinate.q + tile.coordinate.r) * sqrt(3) / 2 * unit, y: CGFloat(3 * tile.coordinate.r) / 2 * unit) }
    func update(state: GameState, placement: Placement?, selected: GameAction?, inputEnabled: Bool, preferences: Preferences, reduceMotion: Bool, events: [GameEvent] = []) {
        if self.state?.seed != state.seed || (renderedRevision ?? 0) > state.revision {
            seenEvents.removeAll(); cameraAdjusted = false
        }
        guard renderedRevision != state.revision || self.placement != placement || renderedPreferences != preferences || renderedReducedMotion != reduceMotion else {
            updatePlacement(kind: placement, selected: selected, enabled: inputEnabled, reducedMotion: reduceMotion || preferences.reducedMotion)
            return
        }
        renderedPreferences = preferences; renderedReducedMotion = reduceMotion
        let fresh = self.state == nil
        let newEvents = events.enumerated().compactMap { index, event -> GameEvent? in
            let key = event.id ?? "\(state.seed):\(state.revision):\(index)"
            return seenEvents.insert(key).inserted ? event : nil
        }
        let previousRobber = self.state.map { center($0.board.hexes[$0.robber]) }
        let animate = preferences.speed != .instant && !newEvents.isEmpty && !fresh
        renderedRevision = state.revision
        self.state = state; self.placement = placement; zoomSensitivity = CGFloat(preferences.zoomSensitivity)
        legal = state.legalActions(for: state.decisionPlayer)
        if state.players[state.decisionPlayer].difficulty != nil { legal = [] }
        clearPlacement()
        world.removeAllChildren()
        // Quiet ocean contours frame the island without continuous redraws or textures.
        for ring in 0..<4 {
            let contour = SKShapeNode(ellipseOf: CGSize(width: CGFloat(490 + ring * 27), height: CGFloat(460 + ring * 27)))
            contour.strokeColor = UIColor(red: 0.19, green: 0.43, blue: 0.47, alpha: 0.12 - CGFloat(ring) * 0.02)
            contour.lineWidth = 2; world.addChild(contour)
        }
        for (h, tile) in state.board.hexes.enumerated() {
            let path = CGMutablePath()
            let points = tile.vertices.map { point(state.board.vertices[$0]) }
            path.addLines(between: points); path.closeSubpath()
            let shadow = SKShapeNode(path: path); shadow.position.y = -5; shadow.fillColor = UIColor.black.withAlphaComponent(0.3); shadow.strokeColor = .clear; world.addChild(shadow)
            let shape = SKShapeNode(path: path)
            shape.fillColor = tile.resource.map { UIColor(Theme.resources[$0.rawValue]) } ?? UIColor(red: 0.77, green: 0.63, blue: 0.39, alpha: 1)
            shape.strokeColor = UIColor(Theme.parchment).withAlphaComponent(preferences.highContrast ? 0.9 : 0.65); shape.lineWidth = 2.5
            world.addChild(shape)
            let c = center(tile)
            terrainArt(tile.resource, center: c, index: h)
            if preferences.showLabels {
                let name = label(tile.resource?.name.uppercased() ?? "DESERT", size: 7, color: .black.withAlphaComponent(0.6))
                name.position = CGPoint(x: c.x, y: c.y - 36); world.addChild(name)
            }
            if let number = tile.number {
                let token = SKShapeNode(circleOfRadius: 16); token.position = c; token.fillColor = UIColor(Theme.parchment)
                token.strokeColor = UIColor(red: 0.45, green: 0.32, blue: 0.17, alpha: 0.8); token.lineWidth = 1.5; world.addChild(token)
                let red = number == 6 || number == 8
                let text = label("\(number)", size: 18, color: red ? UIColor(red: 0.66, green: 0.19, blue: 0.13, alpha: 1) : UIColor(Theme.ocean))
                text.position = CGPoint(x: c.x, y: c.y + 2); world.addChild(text)
                let pips = label(String(repeating: "•", count: tile.pips), size: 8, color: red ? .systemRed : .darkGray)
                pips.position = CGPoint(x: c.x, y: c.y - 10); world.addChild(pips)
            }
        }
        for port in state.board.ports {
            let e = state.board.edges[port.edge], a = point(state.board.vertices[e.a]), b = point(state.board.vertices[e.b])
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            let length = max(1, hypot(mid.x, mid.y)), outward = CGPoint(x: mid.x / length * 33, y: mid.y / length * 33)
            let destination = CGPoint(x: mid.x + outward.x, y: mid.y + outward.y)
            for source in [a, b] { line(source, destination, color: UIColor(Theme.parchment).withAlphaComponent(0.5), width: 2) }
            let harbor = SKShapeNode(rectOf: CGSize(width: 62, height: 30), cornerRadius: 6)
            harbor.name = "port-label"; harbor.position = destination; harbor.fillColor = UIColor(Theme.panel); harbor.strokeColor = UIColor(Theme.gold); world.addChild(harbor)
            let text = label(port.resource == nil ? "3:1" : "2:1", size: 12, color: UIColor(Theme.parchment))
            text.position = CGPoint(x: port.resource == nil ? 0 : -13, y: 0); harbor.addChild(text)
            if let resource = port.resource {
                let icon = SKSpriteNode(texture: SKTexture(imageNamed: resource.assetName))
                icon.size = CGSize(width: 26, height: 26); icon.position = CGPoint(x: 16, y: 0)
                harbor.addChild(icon)
            }
        }
        for e in state.roads.keys.sorted() {
            let owner = state.roads[e]!, edge = state.board.edges[e], a = point(state.board.vertices[edge.a]), b = point(state.board.vertices[edge.b])
            line(a, b, color: UIColor.black.withAlphaComponent(0.6), width: 10)
            line(a, b, color: UIColor(Theme.players[owner]), width: 7, name: "road-\(e)")
            line(CGPoint(x: a.x, y: a.y + 1.5), CGPoint(x: b.x, y: b.y + 1.5), color: .white.withAlphaComponent(0.3), width: 1)
        }
        for v in state.buildings.keys.sorted() {
            let building = state.buildings[v]!, c = point(state.board.vertices[v])
            let path = CGMutablePath()
            if building.city {
                path.addLines(between: [CGPoint(x: -13, y: -9), CGPoint(x: -13, y: 10), CGPoint(x: -7, y: 16), CGPoint(x: 0, y: 10), CGPoint(x: 0, y: 4), CGPoint(x: 11, y: 4), CGPoint(x: 11, y: -9)])
            } else { path.addLines(between: [CGPoint(x: -9, y: -8), CGPoint(x: -9, y: 4), CGPoint(x: 0, y: 12), CGPoint(x: 9, y: 4), CGPoint(x: 9, y: -8)]) }
            path.closeSubpath()
            let house = SKShapeNode(path: path); house.name = "building-\(v)"; house.position = c; house.fillColor = UIColor(Theme.players[building.owner]); house.strokeColor = UIColor(Theme.ocean); house.lineWidth = 2.5; world.addChild(house)
            let badge = label("\(building.owner + 1)", size: 9, color: UIColor(Theme.ocean)); badge.position = c; world.addChild(badge)
        }
        let robberCenter = center(state.board.hexes[state.robber])
        let robberGroup = SKNode(); robberGroup.position = robberCenter; world.addChild(robberGroup)
        let robber = SKShapeNode(ellipseOf: CGSize(width: 17, height: 27)); robber.position = CGPoint(x: 24, y: 10)
        robber.fillColor = UIColor(Theme.ocean); robber.strokeColor = UIColor(Theme.parchment); robber.lineWidth = 1.5; robberGroup.addChild(robber)
        let head = SKShapeNode(circleOfRadius: 6); head.position = CGPoint(x: 24, y: 26); head.fillColor = UIColor(Theme.ocean); head.strokeColor = UIColor(Theme.parchment); robberGroup.addChild(head)
        if animate, !reduceMotion, !preferences.reducedMotion, let previousRobber, previousRobber != robberCenter {
            robberGroup.position = previousRobber
            let move = SKAction.move(to: robberCenter, duration: preferences.speed.robberDuration); move.timingMode = .easeInEaseOut; robberGroup.run(move)
        }
        updatePlacement(kind: placement, selected: selected, enabled: inputEnabled, reducedMotion: reduceMotion || preferences.reducedMotion)
        if animate { animateEvents(newEvents, state: state, speed: preferences.speed, reducedMotion: reduceMotion || preferences.reducedMotion) }
        if fresh { resetCamera() }
        updateScreenDetails()
    }
    private func animateEvents(_ events: [GameEvent], state: GameState, speed: PlaybackSpeed, reducedMotion: Bool) {
        let duration = speed.highlightDuration
        for event in events {
            switch event.kind {
            case .build:
                guard let location = event.location else { continue }
                let p: CGPoint
                if event.message == "Built a road" {
                    let e = state.board.edges[location], a = point(state.board.vertices[e.a]), b = point(state.board.vertices[e.b])
                    p = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                } else { p = point(state.board.vertices[location]) }
                if event.message == "Built a road", let road = world.childNode(withName: "road-\(location)") {
                    road.alpha = 0.1; road.run(.fadeIn(withDuration: speed.buildingDuration))
                }
                if event.message != "Built a road", let piece = world.childNode(withName: "building-\(location)"), !reducedMotion {
                    piece.setScale(0.15)
                    let grow = SKAction.scale(to: 1, duration: speed.buildingDuration); grow.timingMode = .easeOut
                    piece.run(grow)
                }
                if !reducedMotion { burst(at: p, color: UIColor(Theme.players[event.player]), duration: speed.buildingDuration) }
            case .dice:
                for (h, tile) in state.board.hexes.enumerated() where tile.number == state.dice.reduce(0, +) {
                    let glow = SKShapeNode(circleOfRadius: 19); glow.name = "production-token"; glow.position = center(tile)
                    glow.strokeColor = h == state.robber ? .systemRed : .systemGreen
                    glow.lineWidth = max(3, 2 * boardCamera.xScale); glow.glowWidth = 2
                    world.addChild(glow)
                    if h == state.robber {
                        let blocked = label("×", size: 16, color: .systemRed)
                        blocked.position = CGPoint(x: center(tile).x + 25, y: center(tile).y - 22); world.addChild(blocked)
                        blocked.run(.sequence([.wait(forDuration: duration), .removeFromParent()]))
                    }
                    let pulse = reducedMotion ? SKAction.wait(forDuration: duration) : .repeat(.sequence([
                        .fadeAlpha(to: 0.3, duration: duration / 6), .fadeAlpha(to: 1, duration: duration / 6)
                    ]), count: 3)
                    glow.run(.sequence([pulse, .removeFromParent()]))
                }
            case .production, .trade, .card, .theft, .award:
                if event.kind == .card && event.message == "Drew a development card" {
                    let back = SKShapeNode(rectOf: CGSize(width: 34, height: 48), cornerRadius: 5)
                    back.fillColor = UIColor(Theme.panel); back.strokeColor = UIColor(Theme.gold); back.lineWidth = 3
                    back.position = CGPoint(x: 0, y: 180); world.addChild(back)
                    let crest = label("◇", size: 26, color: UIColor(Theme.gold)); back.addChild(crest)
                    let travel = reducedMotion ? SKAction.wait(forDuration: duration) : .moveBy(x: CGFloat(event.player - 1) * 45, y: 45, duration: duration)
                    back.run(.sequence([.group([travel, .fadeOut(withDuration: duration)]), .removeFromParent()]))
                    continue
                }
                let symbol: String
                switch event.kind { case .production: symbol = "+"; case .trade: symbol = "⇄"; case .card: symbol = "▣"; case .theft: symbol = "↗"; default: symbol = "★" }
                let text = label(symbol, size: 36, color: UIColor(Theme.gold)); text.position = CGPoint(x: 0, y: 190); world.addChild(text)
                text.run(.sequence([.group([reducedMotion ? .wait(forDuration: duration) : .moveBy(x: 0, y: 35, duration: duration), .fadeOut(withDuration: duration)]), .removeFromParent()]))
            case .victory:
                if reducedMotion { continue }
                for i in 0..<12 { burst(at: CGPoint(x: CGFloat(i % 4 - 2) * 100, y: CGFloat(i / 4 - 1) * 100), color: UIColor(Theme.gold), duration: duration * 2) }
            default: break
            }
        }
    }
    private func burst(at point: CGPoint, color: UIColor, duration: Double) {
        for i in 0..<8 {
            let mote = SKShapeNode(circleOfRadius: 3); mote.fillColor = color; mote.strokeColor = .clear; mote.position = point; world.addChild(mote)
            let angle = CGFloat(i) * .pi / 4
            mote.run(.sequence([.group([.moveBy(x: cos(angle) * 30, y: sin(angle) * 30, duration: duration), .fadeOut(withDuration: duration)]), .removeFromParent()]))
        }
    }
    private func label(_ text: String, size: CGFloat, color: UIColor) -> SKLabelNode {
        let node = SKLabelNode(fontNamed: "AvenirNext-DemiBold"); node.text = text; node.fontSize = size; node.fontColor = color; node.verticalAlignmentMode = .center; return node
    }
    private func line(_ a: CGPoint, _ b: CGPoint, color: UIColor, width: CGFloat, name: String? = nil) {
        let path = CGMutablePath(); path.move(to: a); path.addLine(to: b)
        let node = SKShapeNode(path: path); node.name = name; node.strokeColor = color; node.lineWidth = width; node.lineCap = .round; world.addChild(node)
    }
    private func clearPlacement() {
        for node in placementNodes.values { node.removeAllActions() }
        placementLayer.removeAllChildren(); placementLayer.removeFromParent()
        placementNodes.removeAll(); legal = []
        preview = PlacementPreview(legal: [], kind: nil, selected: nil)
    }
    func selectPlacement(_ action: GameAction?) {
        updatePlacement(kind: placement, selected: action, enabled: !legal.isEmpty, reducedMotion: placementReducedMotion)
    }
    func stopPlacement() { clearPlacement() }
    private func updatePlacement(kind: Placement?, selected: GameAction?, enabled: Bool, reducedMotion: Bool) {
        guard let state else { return }
        let actions = enabled ? state.legalActions(for: state.decisionPlayer) : []
        let next = PlacementPreview(legal: actions, kind: kind, selected: selected)
        let rebuild = next.targets != preview.targets
        let oldSelection = preview.selected
        let motionChanged = placementReducedMotion != reducedMotion
        if rebuild {
            clearPlacement()
            placementLayer.zPosition = 100
            world.addChild(placementLayer)
            for target in next.targets {
                let node: SKShapeNode
                switch target {
                case .road(let e):
                    let edge = state.board.edges[e]
                    let path = CGMutablePath(); path.move(to: point(state.board.vertices[edge.a])); path.addLine(to: point(state.board.vertices[edge.b]))
                    node = SKShapeNode(path: path); node.lineCap = .round
                case .settlement(let v), .city(let v):
                    node = SKShapeNode(circleOfRadius: target.kind == .city ? 15 : 12); node.position = point(state.board.vertices[v])
                case .robber(let h):
                    node = SKShapeNode(circleOfRadius: 22); node.position = center(state.board.hexes[h])
                }
                placementLayer.addChild(node); placementNodes[target] = node
            }
        }
        preview = next; placementReducedMotion = reducedMotion
        legal = next.targets.map(\.action)
        for target in next.targets where rebuild || motionChanged || target == oldSelection || target == next.selected {
            guard let node = placementNodes[target] else { continue }
            node.removeAction(forKey: "legal-pulse")
            let chosen = target == next.selected
            node.strokeColor = UIColor(chosen ? Theme.parchment : Theme.gold)
            node.fillColor = UIColor(Theme.gold).withAlphaComponent(chosen ? 0.35 : 0.15)
            node.lineWidth = target.kind == .road ? (chosen ? 10 : 7) : (chosen ? 4 : 2)
            node.glowWidth = chosen ? 2 : 0
            node.alpha = CGFloat(next.opacity(for: target))
            if next.pulses(target, reduceMotion: reducedMotion) {
                let down = SKAction.fadeAlpha(to: CGFloat(PlacementPreview.minimumOpacity), duration: PlacementPreview.cycleDuration / 2)
                let up = SKAction.fadeAlpha(to: CGFloat(PlacementPreview.maximumOpacity), duration: PlacementPreview.cycleDuration / 2)
                down.timingMode = .easeInEaseOut; up.timingMode = .easeInEaseOut
                node.run(.repeatForever(.sequence([down, up])), withKey: "legal-pulse")
            }
        }
    }
    private func terrainArt(_ resource: Resource?, center c: CGPoint, index: Int) {
        let name = "terrain-" + (resource.map { ["wood", "brick", "wool", "wheat", "ore"][$0.rawValue] } ?? "desert")
        let texture: SKTexture
        if let cached = terrainTextures[name] { texture = cached }
        else { texture = SKTexture(imageNamed: name); texture.filteringMode = .linear; terrainTextures[name] = texture }
        let tile = SKSpriteNode(texture: texture)
        // The SVG is clipped to this exact pointy hex. A slight inset preserves its border.
        tile.size = CGSize(width: sqrt(3) * unit * 0.98, height: 2 * unit * 0.98)
        tile.position = c; world.addChild(tile)
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first { touchStart = touch.location(in: self); lastPoint = touch.location(in: self); dragged = false }
        if let all = event?.allTouches, all.count == 2 {
            let pair = Array(all); pinchDistance = distance(pair[0].location(in: view), pair[1].location(in: view)); dragged = true
        }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let all = event?.allTouches, all.count == 2 {
            let pair = Array(all), d = distance(pair[0].location(in: view), pair[1].location(in: view))
            if let previous = pinchDistance, d > 0 { cameraAdjusted = true; boardCamera.setScale(min(fittedScale * 2, max(fittedScale * 0.25, boardCamera.xScale * pow(previous / d, zoomSensitivity)))) }
            updateScreenDetails(); pinchDistance = d; dragged = true; return
        }
        guard let touch = touches.first, let previous = lastPoint else { return }
        let point = touch.location(in: self)
        if let start = touchStart, distance(point, start) > 6 { dragged = true }
        if dragged { cameraAdjusted = true; boardCamera.position.x += previous.x - point.x; boardCamera.position.y += previous.y - point.y }
        lastPoint = touch.location(in: self)
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        defer { pinchDistance = nil; touchStart = nil; lastPoint = nil }
        guard let touch = touches.first else { return }
        if touch.tapCount == 2 { resetCamera(); return }
        guard !dragged, let state else { return }
        let point = touch.location(in: world)
        var candidates: [(GameAction, CGFloat)] = []
        for action in legal {
            switch action {
            case .settlement(let v) where placement == .settlement, .city(let v) where placement == .city:
                candidates.append((action, distance(point, self.point(state.board.vertices[v]))))
            case .road(let e) where placement == .road:
                let edge = state.board.edges[e], a = self.point(state.board.vertices[edge.a]), b = self.point(state.board.vertices[edge.b])
                candidates.append((action, segmentDistance(point, a, b)))
            case .moveRobber(let h) where placement == .robber: candidates.append((action, distance(point, center(state.board.hexes[h]))))
            default: break
            }
        }
        if let best = candidates.min(by: { $0.1 < $1.1 }), best.1 < max(12, 22 * boardCamera.xScale) { select?(best.0) }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { pinchDistance = nil; touchStart = nil; lastPoint = nil; dragged = false }
    private func segmentDistance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let denominator = dx * dx + dy * dy
        let t = denominator == 0 ? 0 : min(1, max(0, ((p.x - a.x) * dx + (p.y - a.y) * dy) / denominator))
        return distance(p, CGPoint(x: a.x + t * dx, y: a.y + t * dy))
    }
    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
}

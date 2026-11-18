import Foundation

public struct HexCoordinate: Codable, Equatable, Hashable, Sendable {
    public var q: Int; public var r: Int
    public init(_ q: Int, _ r: Int) { self.q = q; self.r = r }
    public var radius: Int { max(abs(q), abs(r), abs(q + r)) }
    public func distance(to other: Self) -> Int { Self(q - other.q, r - other.r).radius }
}
/// Exact integer corner lattice: rendering maps x by sqrt(3)/2 and y by 1/2.
public struct Vertex: Codable, Equatable, Sendable {
    public var x: Int; public var y: Int
    public var edges: [Int] = []; public var hexes: [Int] = []
}
public struct Edge: Codable, Equatable, Sendable {
    public var a: Int; public var b: Int; public var hexes: [Int]
    public func other(_ vertex: Int) -> Int { vertex == a ? b : a }
}
public struct HexTile: Codable, Equatable, Sendable {
    public var coordinate: HexCoordinate
    public var resource: Resource?
    public var number: Int?
    public var vertices: [Int]
    public var neighbors: [Int] = []
    public var pips: Int { number.map { 6 - abs(7 - $0) } ?? 0 }
}
public struct Port: Codable, Equatable, Sendable {
    public var edge: Int
    public var resource: Resource?
}
public enum BoardMode: String, Codable, CaseIterable, Sendable { case balanced, variable }
public struct Board: Codable, Equatable, Sendable {
    public var hexes: [HexTile]
    public var vertices: [Vertex]
    public var edges: [Edge]
    public var ports: [Port]

    public static func generate(random: inout SeededRandom, mode: BoardMode = .balanced) -> Board {
        var terrain: [Resource?] = Resource.allCases.flatMap { r in Array(repeating: Optional(r), count: r == .brick || r == .ore ? 3 : 4) }
        terrain.append(nil); random.shuffle(&terrain)
        var board = Board(hexes: [], vertices: [], edges: [], ports: [])
        let corners = [(1, 1), (0, 2), (-1, 1), (-1, -1), (0, -2), (1, -1)]
        var vertexIDs: [String: Int] = [:], edgeIDs: [String: Int] = [:]
        for r in -2...2 { for q in -2...2 where HexCoordinate(q, r).radius <= 2 {
            let h = board.hexes.count
            var vertices: [Int] = []
            for (dx, dy) in corners {
                let x = 2 * q + r + dx, y = 3 * r + dy, key = "\(x),\(y)"
                let v: Int
                if let existing = vertexIDs[key] { v = existing } else {
                    v = board.vertices.count; vertexIDs[key] = v; board.vertices.append(Vertex(x: x, y: y))
                }
                board.vertices[v].hexes.append(h); vertices.append(v)
            }
            for i in 0..<6 {
                let a = min(vertices[i], vertices[(i + 1) % 6]), b = max(vertices[i], vertices[(i + 1) % 6]), key = "\(a):\(b)"
                if let e = edgeIDs[key] { board.edges[e].hexes.append(h) } else {
                    let e = board.edges.count; edgeIDs[key] = e
                    board.edges.append(Edge(a: a, b: b, hexes: [h]))
                    board.vertices[a].edges.append(e); board.vertices[b].edges.append(e)
                }
            }
            board.hexes.append(HexTile(coordinate: HexCoordinate(q, r), resource: terrain[h], number: nil, vertices: vertices))
        } }
        for h in board.hexes.indices {
            board.hexes[h].neighbors = board.hexes.indices.filter { board.hexes[h].coordinate.distance(to: board.hexes[$0].coordinate) == 1 }
        }
        // A–R number sequence traverses the outer ring, inner ring, then center, skipping desert.
        let sequence = [5, 2, 6, 3, 8, 10, 9, 12, 11, 4, 8, 10, 9, 4, 5, 6, 3, 11]
        var spiral: [Int] = []
        let rotation = random.index(6)
        let directions = [(0, 1), (-1, 1), (-1, 0), (0, -1), (1, -1), (1, 0)]
        for radius in [2, 1] {
            var c = HexCoordinate(radius, -radius)
            for side in 0..<6 { for _ in 0..<radius {
                var rotated = c
                for _ in 0..<rotation { rotated = HexCoordinate(-rotated.r, rotated.q + rotated.r) }
                spiral.append(board.hexes.firstIndex { $0.coordinate == rotated }!)
                c.q += directions[side].0; c.r += directions[side].1
            } }
        }
        spiral.append(board.hexes.firstIndex { $0.coordinate.radius == 0 }!)
        var n = 0
        for h in spiral where board.hexes[h].resource != nil { board.hexes[h].number = sequence[n]; n += 1 }
        if mode == .balanced {
            // Bounded rejection, retaining a known-valid spiral as a fallback.
            let original = board.hexes.map(\.number)
            var numbers = sequence
            for attempt in 0..<2_000 {
                random.shuffle(&numbers); var i = 0
                for h in board.hexes.indices where board.hexes[h].resource != nil { board.hexes[h].number = numbers[i]; i += 1 }
                if board.redTokensSeparated { break }
                if attempt == 1_999 { for h in board.hexes.indices { board.hexes[h].number = original[h] } }
            }
        }
        // Walk the 30 coastal edges. Nine non-overlapping pairs, spaced 3/3/4 edges.
        let coastal = board.edges.indices.filter { board.edges[$0].hexes.count == 1 }
        var coast: [Int] = [], v = board.edges[coastal[0]].a, previous = -1
        for _ in 0..<coastal.count {
            let e = board.vertices[v].edges.first { board.edges[$0].hexes.count == 1 && $0 != previous }!
            coast.append(e); v = board.edges[e].other(v); previous = e
        }
        var types: [Resource?] = [nil, nil, nil, nil] + Resource.allCases.map { Optional($0) }
        random.shuffle(&types)
        let offset = random.index(30)
        for (i, position) in [0, 3, 6, 10, 13, 16, 20, 23, 26].enumerated() {
            board.ports.append(Port(edge: coast[(position + offset) % 30], resource: types[i]))
        }
        return board
    }
    public var redTokensSeparated: Bool {
        hexes.indices.allSatisfy { h in
            guard [6, 8].contains(hexes[h].number ?? 0) else { return true }
            return hexes[h].neighbors.allSatisfy { ![6, 8].contains(hexes[$0].number ?? 0) }
        }
    }
    public func validate() throws {
        func check(_ valid: Bool) throws { if !valid { throw RuleError("The saved island contains invalid geometry or terrain.") } }
        try check(hexes.count == 19 && vertices.count == 54 && edges.count == 72 && ports.count == 9)
        try check(Set(hexes.map(\.coordinate)).count == 19 && hexes.allSatisfy { $0.coordinate.radius <= 2 })
        try check(Set(vertices.map { "\($0.x),\($0.y)" }).count == 54)
        try check(hexes.compactMap(\.number).sorted() == [2,3,3,4,4,5,5,6,6,8,8,9,9,10,10,11,11,12])
        try check(hexes.filter { $0.resource == nil }.count == 1 && hexes.allSatisfy { ($0.resource == nil) == ($0.number == nil) })
        for r in Resource.allCases { try check(hexes.filter { $0.resource == r }.count == (r == .brick || r == .ore ? 3 : 4)) }
        for (h, tile) in hexes.enumerated() {
            try check(tile.vertices.count == 6 && Set(tile.vertices).count == 6 && tile.vertices.allSatisfy { vertices.indices.contains($0) })
            try check(tile.neighbors == hexes.indices.filter { tile.coordinate.distance(to: hexes[$0].coordinate) == 1 })
            let corners = [(1,1),(0,2),(-1,1),(-1,-1),(0,-2),(1,-1)]
            for (i, v) in tile.vertices.enumerated() {
                try check(vertices[v].x == 2 * tile.coordinate.q + tile.coordinate.r + corners[i].0 && vertices[v].y == 3 * tile.coordinate.r + corners[i].1)
                try check(vertices[v].hexes.contains(h))
            }
        }
        try check(Set(edges.map { "\($0.a):\($0.b)" }).count == 72)
        for (e, edge) in edges.enumerated() {
            try check(vertices.indices.contains(edge.a) && vertices.indices.contains(edge.b) && edge.a < edge.b)
            try check(edge.hexes.count >= 1 && edge.hexes.count <= 2 && edge.hexes.allSatisfy { hexes.indices.contains($0) })
            try check(vertices[edge.a].edges.contains(e) && vertices[edge.b].edges.contains(e))
            for h in edge.hexes {
                let vs = hexes[h].vertices
                try check((0..<6).contains { Set([vs[$0], vs[($0 + 1) % 6]]) == Set([edge.a, edge.b]) })
            }
        }
        for (v, vertex) in vertices.enumerated() {
            try check(vertex.edges.count >= 2 && vertex.edges.count <= 3 && Set(vertex.edges).count == vertex.edges.count)
            try check(vertex.edges.allSatisfy { edges.indices.contains($0) && (edges[$0].a == v || edges[$0].b == v) })
            try check(vertex.hexes == hexes.indices.filter { hexes[$0].vertices.contains(v) })
        }
        try check(ports.allSatisfy { edges.indices.contains($0.edge) && edges[$0.edge].hexes.count == 1 })
        try check(Set(ports.flatMap { [edges[$0.edge].a, edges[$0.edge].b] }).count == 18)
        try check(ports.filter { $0.resource == nil }.count == 4 && Set(ports.compactMap(\.resource)).count == 5)
    }
}

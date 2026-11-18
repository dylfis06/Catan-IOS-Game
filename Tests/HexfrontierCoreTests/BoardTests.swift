import XCTest
@testable import HexfrontierCore

final class BoardTests: XCTestCase {
    func testGeometryAndDistributionAcrossSeeds() throws {
        for seed in 0..<250 {
            var rng = SeededRandom(seed: UInt64(seed))
            let b = Board.generate(random: &rng)
            XCTAssertEqual(b.hexes.count, 19); XCTAssertEqual(b.vertices.count, 54); XCTAssertEqual(b.edges.count, 72)
            XCTAssertEqual(Set(b.vertices.map { "\($0.x),\($0.y)" }).count, 54)
            XCTAssertEqual(b.hexes.filter { $0.resource == nil }.count, 1)
            for r in Resource.allCases { XCTAssertEqual(b.hexes.filter { $0.resource == r }.count, r == .brick || r == .ore ? 3 : 4) }
            XCTAssertEqual(b.hexes.compactMap(\.number).sorted(), [2,3,3,4,4,5,5,6,6,8,8,9,9,10,10,11,11,12])
            XCTAssertTrue(b.redTokensSeparated)
            XCTAssertEqual(b.ports.count, 9)
            XCTAssertEqual(b.ports.filter { $0.resource == nil }.count, 4)
            XCTAssertEqual(Set(b.ports.compactMap(\.resource)).count, 5)
            XCTAssertEqual(Set(b.ports.flatMap { [b.edges[$0.edge].a, b.edges[$0.edge].b] }).count, 18)
            for port in b.ports { XCTAssertEqual(b.edges[port.edge].hexes.count, 1) }
            for (e, edge) in b.edges.enumerated() {
                XCTAssertTrue(b.vertices[edge.a].edges.contains(e)); XCTAssertTrue(b.vertices[edge.b].edges.contains(e))
                XCTAssertNotEqual(edge.a, edge.b)
            }
            var visited: Set<Int> = [0], queue = [0]
            while let v = queue.popLast() { for e in b.vertices[v].edges { let n = b.edges[e].other(v); if visited.insert(n).inserted { queue.append(n) } } }
            XCTAssertEqual(visited.count, 54)
        }
    }
    func testVariableSpiralDistributionAndDeterminism() {
        for seed in 0..<100 {
            var a = SeededRandom(seed: UInt64(seed)), b = a
            let first = Board.generate(random: &a, mode: .variable)
            XCTAssertEqual(first, Board.generate(random: &b, mode: .variable))
            XCTAssertEqual(first.hexes.compactMap(\.number).sorted(), [2,3,3,4,4,5,5,6,6,8,8,9,9,10,10,11,11,12])
            XCTAssertTrue(first.redTokensSeparated)
        }
    }
    func testRandomReproducibilityAndDiceBoundaries() {
        var a = SeededRandom(seed: 123), b = a
        var counts = Array(repeating: 0, count: 6)
        for _ in 0..<60_000 { let n = a.index(6); XCTAssertEqual(n, b.index(6)); XCTAssertTrue((0..<6).contains(n)); counts[n] += 1 }
        for count in counts { XCTAssertTrue((9_500...10_500).contains(count)) }
    }
}

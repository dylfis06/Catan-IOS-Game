import Foundation

public enum LongestRoadCalculator {
    public static func length(player: Int, board: Board, roads: [Int: Int], buildings: [Int: Building]) -> Int {
        func walk(_ vertex: Int, _ used: Set<Int>) -> Int {
            if !used.isEmpty, let building = buildings[vertex], building.owner != player { return used.count }
            var best = used.count
            for edge in board.vertices[vertex].edges where roads[edge] == player && !used.contains(edge) {
                var next = used; next.insert(edge)
                best = max(best, walk(board.edges[edge].other(vertex), next))
            }
            return best
        }
        let starts = Set(roads.filter { $0.value == player }.flatMap { [board.edges[$0.key].a, board.edges[$0.key].b] })
        return starts.map { walk($0, []) }.max() ?? 0
    }
}

import Foundation

// MARK: - Platformer A* Navigation Graph (Multi-Level Shortest-Path Routing)

enum NavEdgeKind: Sendable {
    case walk
    case jump
    case jumpPad
    case dropThrough
    case dropOff
}

struct NavNode: Sendable {
    let id: Int
    let x: Double
    let y: Double // surface topY where fighter feet stand
    let isOneWay: Bool
    let isJumpPad: Bool
}

struct NavEdge: Sendable {
    let to: Int
    let cost: Double
    let kind: NavEdgeKind
    let key: Int
}

struct NavPathStep: Sendable {
    let fromNodeId: Int
    let nodeId: Int
    let edgeKind: NavEdgeKind
    let edgeKey: Int
}

struct ArenaNavGraph: Sendable {
    let nodes: [NavNode]
    let adjacency: [[NavEdge]]
    let solidsNoBorder: [SolidBlock]

    init(map: ArenaMap) {
        var builtNodes: [NavNode] = []

        // 1. Sample walkable nodes across solid floors & platforms (every ~155px)
        for solid in map.solids where solid.kind != .border && solid.kind != .chokePillar && solid.kind != .chokeBeam && solid.rect.w >= 60 {
            let r = solid.rect
            let minX = max(56.0, r.minX + 32.0)
            let maxX = min(map.width - 56.0, r.maxX - 32.0)
            guard maxX >= minX else { continue }
            let count = max(1, Int(ceil((maxX - minX) / 155.0)) + 1)
            for k in 0..<count {
                let t = count == 1 ? 0.5 : Double(k) / Double(count - 1)
                let nx = minX + (maxX - minX) * t
                let ny = r.maxY
                // Skip if a solid block sits right on top of this spot
                let bodyBox = Rect2D(x: nx - 14, y: ny + 4, w: 28, h: 40)
                if map.solids.contains(where: { $0.rect.intersects(bodyBox) }) { continue }
                builtNodes.append(NavNode(id: builtNodes.count, x: nx, y: ny, isOneWay: false, isJumpPad: false))
            }
        }

        // 2. Sample walkable nodes on every one-way grate
        for plat in map.oneWayPlatforms where plat.rect.w >= 50 {
            let r = plat.rect
            let minX = max(56.0, r.minX + 26.0)
            let maxX = min(map.width - 56.0, r.maxX - 26.0)
            guard maxX >= minX else { continue }
            let count = max(1, Int(ceil((maxX - minX) / 155.0)) + 1)
            for k in 0..<count {
                let t = count == 1 ? 0.5 : Double(k) / Double(count - 1)
                let nx = minX + (maxX - minX) * t
                builtNodes.append(NavNode(id: builtNodes.count, x: nx, y: r.maxY, isOneWay: true, isJumpPad: false))
            }
        }

        // 3. Add a dedicated node at every Jump Pad center
        for pad in map.jumpPads {
            builtNodes.append(NavNode(id: builtNodes.count, x: pad.rect.midX, y: pad.rect.minY, isOneWay: false, isJumpPad: true))
        }

        // 4. Build directed platformer traversal edges
        var adj: [[NavEdge]] = Array(repeating: [], count: builtNodes.count)
        let solidsNoBorder = map.solids.filter { $0.kind != .border }

        func hasWallBetween(_ a: NavNode, _ b: NavNode) -> Bool {
            let lx = min(a.x, b.x) + 6
            let rx = max(a.x, b.x) - 6
            guard rx > lx else { return false }
            let midY = max(a.y, b.y) + 14
            let probe = Rect2D(x: lx, y: midY, w: rx - lx, h: 24)
            return solidsNoBorder.contains { $0.kind != .floor && $0.rect.h >= 34 && $0.rect.intersects(probe) }
        }

        func hasSolidCeilingAbove(_ x: Double, fromY: Double, toY: Double) -> Bool {
            guard toY > fromY + 10 else { return false }
            let probe = Rect2D(x: x - 16, y: fromY + 34, w: 32, h: (toY - fromY) - 18)
            return solidsNoBorder.contains { $0.rect.intersects(probe) }
        }

        for i in 0..<builtNodes.count {
            let a = builtNodes[i]

            for j in 0..<builtNodes.count where i != j {
                let b = builtNodes[j]
                let dx = b.x - a.x
                let adx = abs(dx)
                let dy = b.y - a.y
                let dist = hypot(dx, dy)
                let key = i * 10000 + j

                // A. Horizontal Walk on same tier
                if abs(dy) <= 18 && adx <= 210 {
                    if !hasWallBetween(a, b) {
                        adj[i].append(NavEdge(to: j, cost: dist, kind: .walk, key: key))
                        continue
                    }
                }

                // B. Jump Pad high launch (only if vertical launch shaft at a.x is clear of solids up to b.y!)
                if a.isJumpPad && dy > 70 && dy <= 470 && adx <= 320 {
                    if !hasSolidCeilingAbove(a.x, fromY: a.y, toY: b.y + 12) {
                        adj[i].append(NavEdge(to: j, cost: dist * 0.72, kind: .jumpPad, key: key))
                    }
                    continue
                }

                // C. Drop straight through a one-way grate
                if a.isOneWay && dy < -50 && dy >= -280 && adx <= 120 {
                    adj[i].append(NavEdge(to: j, cost: dist * 0.90, kind: .dropThrough, key: key))
                    continue
                }

                // D. Drop off a ledge to a lower platform
                if dy < -40 && dy >= -300 && adx <= 230 && adx >= 20 {
                    if !hasWallBetween(a, b) {
                        adj[i].append(NavEdge(to: j, cost: dist * 0.95, kind: .dropOff, key: key))
                        continue
                    }
                }

                // E. Single or Double Jump up / across gap:
                // Never jump straight up into a solid underside! Takeoff x must be clear up to b.y + 24.
                if dy >= -35 && dy <= 212 && adx <= 245 {
                    let takeoffClear = !hasSolidCeilingAbove(a.x, fromY: a.y, toY: max(a.y + 85, b.y + 24))
                    let midX = (a.x + b.x) * 0.5
                    let midClear = !hasSolidCeilingAbove(midX, fromY: a.y + 20, toY: b.y - 4)
                    // Also cannot jump straight up into an overhead solid ceiling from directly underneath it (low floor mounds <= 72px are fine!)
                    let solidUndersideBlocked = (!b.isOneWay && dy > 76 && adx < 55)
                    if takeoffClear && midClear && !solidUndersideBlocked {
                        adj[i].append(NavEdge(to: j, cost: dist * 1.15 + max(0, dy) * 0.22, kind: .jump, key: key))
                    }
                }
            }
        }

        self.nodes = builtNodes
        self.adjacency = adj
        self.solidsNoBorder = solidsNoBorder
    }

    func nearestNode(x: Double, y: Double) -> Int? {
        var bestIdx: Int?
        var bestScore = Double.greatestFiniteMagnitude
        for node in nodes {
            // Weight vertical difference higher so we strongly prefer a node on our current floor,
            // and heavily penalize nodes separated from (x, y) by a solid floor/ceiling!
            var score = abs(node.x - x) + abs(node.y - y) * 2.2
            let loY = min(y, node.y) + 8
            let hiY = max(y, node.y) - 4
            if hiY > loY + 6 {
                let probe = Rect2D(x: min(x, node.x) - 4, y: loY, w: max(8, abs(node.x - x) + 8), h: hiY - loY)
                if solidsNoBorder.contains(where: { $0.rect.intersects(probe) }) {
                    score += 1200.0
                }
            }
            if score < bestScore {
                bestScore = score
                bestIdx = node.id
            }
        }
        return bestIdx
    }

    func findPath(fromX: Double, fromY: Double, toX: Double, toY: Double, blockedEdgeKeys: Set<Int>) -> [NavPathStep] {
        guard let start = nearestNode(x: fromX, y: fromY),
              let goal = nearestNode(x: toX, y: toY)
        else {
            return []
        }
        if start == goal {
            return [NavPathStep(fromNodeId: start, nodeId: goal, edgeKind: .walk, edgeKey: -1)]
        }

        let n = nodes.count
        var gScore = Array(repeating: Double.greatestFiniteMagnitude, count: n)
        var fScore = Array(repeating: Double.greatestFiniteMagnitude, count: n)
        var cameFrom = Array(repeating: -1, count: n)
        var edgeKindUsed = Array(repeating: NavEdgeKind.walk, count: n)
        var edgeKeyUsed = Array(repeating: -1, count: n)
        var closed = Array(repeating: false, count: n)

        let goalNode = nodes[goal]
        gScore[start] = 0
        fScore[start] = hypot(goalNode.x - nodes[start].x, goalNode.y - nodes[start].y)

        var open: [Int] = [start]
        var expansions = 0

        while !open.isEmpty && expansions < 480 {
            expansions += 1
            var bestPos = 0
            var bestF = fScore[open[0]]
            for idx in 1..<open.count {
                let f = fScore[open[idx]]
                if f < bestF {
                    bestF = f
                    bestPos = idx
                }
            }
            let current = open.remove(at: bestPos)
            if current == goal { break }
            if closed[current] { continue }
            closed[current] = true

            for edge in adjacency[current] {
                if closed[edge.to] { continue }
                let penalty = blockedEdgeKeys.contains(edge.key) ? 900.0 : 0.0
                let tentativeG = gScore[current] + edge.cost + penalty
                if tentativeG < gScore[edge.to] {
                    cameFrom[edge.to] = current
                    edgeKindUsed[edge.to] = edge.kind
                    edgeKeyUsed[edge.to] = edge.key
                    gScore[edge.to] = tentativeG
                    let nextNode = nodes[edge.to]
                    fScore[edge.to] = tentativeG + hypot(goalNode.x - nextNode.x, goalNode.y - nextNode.y)
                    if !open.contains(edge.to) {
                        open.append(edge.to)
                    }
                }
            }
        }

        guard cameFrom[goal] != -1 else {
            return []
        }
        var steps: [NavPathStep] = []
        var cur = goal
        while cur != start && cur != -1 {
            let prev = cameFrom[cur]
            steps.append(NavPathStep(fromNodeId: prev, nodeId: cur, edgeKind: edgeKindUsed[cur], edgeKey: edgeKeyUsed[cur]))
            cur = prev
        }
        steps.reverse()
        return steps
    }
}

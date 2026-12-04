import Cocoa

// MARK: - Soft body: the rubbery chain and the two balls

extension Buddy {
    /// Lays the chain and balls out straight from the base.
    func resetChain() {
        let segment = buddyLength / CGFloat(Buddy.nodeCount - 1)
        let d = dirVec
        for i in 0..<Buddy.nodeCount {
            nodes[i] = CGPoint(x: base.x + d.dx * segment * CGFloat(i), y: base.y + d.dy * segment * CGFloat(i))
            prevNodes[i] = nodes[i]
        }
        balls[0] = restPosition(ofBall: 0)
        balls[1] = restPosition(ofBall: 1)
        prevBalls = balls
    }

    /// Where a ball sits when the body is at rest.
    private func restPosition(ofBall j: Int) -> CGPoint {
        let side: CGFloat = j == 0 ? -1 : 1
        let d = dirVec, pr = perpVec
        return CGPoint(x: base.x + d.dx * 13 + pr.dx * 15 * side,
                       y: base.y + d.dy * 13 + pr.dy * 15 * side)
    }

    /// Rubber-like body: every node is a damped spring pulled towards its "straight" position.
    func stepChain() {
        stepNodes()
        stepBalls()
    }

    private func stepNodes() {
        let count = Buddy.nodeCount
        let segment = buddyLength / CGFloat(count - 1)
        let d = dirVec
        nodes[0] = base
        prevNodes[0] = base

        // Verlet integration with a spring towards the ideal straight position
        for i in 1..<count {
            let ideal = CGPoint(x: base.x + d.dx * segment * CGFloat(i), y: base.y + d.dy * segment * CGFloat(i))
            let stiffness: CGFloat = i == 1 ? 0.6 : max(0.14, 0.40 - 0.03 * CGFloat(i))
            let p = nodes[i]
            let vx = (p.x - prevNodes[i].x) * 0.82, vy = (p.y - prevNodes[i].y) * 0.82
            prevNodes[i] = p
            nodes[i] = CGPoint(x: p.x + vx + (ideal.x - p.x) * stiffness,
                               y: p.y + vy + (ideal.y - p.y) * stiffness - 0.06)
        }
        // Keep neighbouring nodes exactly one segment apart
        for _ in 0..<3 {
            for i in 1..<count {
                let vx = nodes[i].x - nodes[i - 1].x, vy = nodes[i].y - nodes[i - 1].y
                let l = max(hypot(vx, vy), 0.001)
                nodes[i] = CGPoint(x: nodes[i - 1].x + vx / l * segment, y: nodes[i - 1].y + vy / l * segment)
            }
        }
    }

    private func stepBalls() {
        let stiffness: CGFloat = state == .falling ? 0.35 : 0.4
        let damping: CGFloat = 0.75
        let gravity: CGFloat = 0.03
        let maxStretch: CGFloat = 5       // tether: balls may fly apart, but only this far

        for j in 0..<2 {
            let rest = restPosition(ofBall: j)
            let p = balls[j]
            let vx = (p.x - prevBalls[j].x) * damping, vy = (p.y - prevBalls[j].y) * damping
            prevBalls[j] = p
            var next = CGPoint(x: p.x + vx + (rest.x - p.x) * stiffness,
                               y: p.y + vy + (rest.y - p.y) * stiffness - gravity)
            let dx = next.x - rest.x, dy = next.y - rest.y
            let distance = hypot(dx, dy)
            if distance > maxStretch {
                next = CGPoint(x: rest.x + dx / distance * maxStretch, y: rest.y + dy / distance * maxStretch)
            }
            balls[j] = next
        }
    }

    /// Jelly jolt: a sideways kick travelling up the body (used on impacts).
    func kick(_ strength: CGFloat) {
        let pr = perpVec, d = dirVec
        let sign: CGFloat = Bool.random() ? 1 : -1
        for i in 1..<Buddy.nodeCount {
            let f = strength * 0.35 * sign * CGFloat(i) / CGFloat(Buddy.nodeCount)
            prevNodes[i].x -= pr.dx * f
            prevNodes[i].y -= pr.dy * f
        }
        for j in 0..<2 {
            prevBalls[j].x += d.dx * strength * 0.3
            prevBalls[j].y += d.dy * strength * 0.3
        }
    }
}

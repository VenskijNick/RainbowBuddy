import Cocoa

// MARK: - Rigid-body physics: one step per state

extension Buddy {
    /// One fixed physics step.
    func tick() {
        let dt = Buddy.physicsStep
        let target: Target
        switch state {
        case .dragging: target = stepDragging(dt: dt)
        case .falling:  target = stepFalling(dt: dt)
        case .stuck:    target = stepStuck()
        }

        let before = base
        base.x += (target.base.x - base.x) * target.baseSpeed
        base.y += (target.base.y - base.y) * target.baseSpeed
        baseVel = CGVector(dx: baseVel.dx * 0.5 + (base.x - before.x) / dt * 0.5,
                           dy: baseVel.dy * 0.5 + (base.y - before.y) / dt * 0.5)
        angle += (target.angle - angle) * target.angleSpeed

        stepChain()
        panel.setFrameOrigin(NSPoint(x: base.x - windowSize / 2, y: base.y - windowSize / 2))
        view.needsDisplay = true
    }

    // MARK: Dragging

    /// Held by the cursor: snaps to a nearby surface, otherwise swings around the grab point.
    private func stepDragging(dt: CGFloat) -> Target {
        refreshSurfaces(every: 0.05)
        let cursor = NSEvent.mouseLocation

        let rawAccel = CGVector(dx: (mouseVel.dx - lastMouseVel.dx) / dt, dy: (mouseVel.dy - lastMouseVel.dy) / dt)
        lastMouseVel = mouseVel
        cursorAccel = CGVector(dx: cursorAccel.dx * 0.8 + rawAccel.dx * 0.2,
                               dy: cursorAccel.dy * 0.8 + rawAccel.dy * 0.2)
        let accelMagnitude = cursorAccel.length
        if accelMagnitude > 12000 {
            cursorAccel.dx *= 12000 / accelMagnitude
            cursorAccel.dy *= 12000 / accelMagnitude
        }

        if let c = snapCandidate(near: cursor) {
            omega = 0
            return Target(base: c.point,
                          angle: nearestUprightAngle(forNormal: c.surface.normal),
                          baseSpeed: 0.4)
        }

        // The body swings around the point you grabbed it by.
        var r = buddyLength / 2 - grabDistance
        if abs(r) < 10 { r = r >= 0 ? 10 : -10 }
        let d = dirVec
        let fx = -cursorAccel.dx, fy = -1900 - cursorAccel.dy      // inertia + gravity
        let torque = (d.dx * r) * fy - (d.dy * r) * fx
        let alpha = torque / (buddyLength * buddyLength / 12 + r * r)
        omega = max(-25, min(25, (omega + alpha * dt) * 0.975))
        angle += omega * dt

        let dn = dirVec
        return Target(base: CGPoint(x: cursor.x - dn.dx * grabDistance, y: cursor.y - dn.dy * grabDistance),
                      angle: angle, baseSpeed: 0.55, angleSpeed: 1)
    }

    // MARK: Falling

    /// Free flight under gravity; sticks by the base to the first edge it crosses.
    private func stepFalling(dt: CGFloat) -> Target {
        refreshSurfaces(every: 0.1)
        vel.dy -= 1500 * dt

        let previousBase = base
        let d0 = dirVec
        var centerOfMass = CGPoint(x: base.x + d0.dx * buddyLength / 2, y: base.y + d0.dy * buddyLength / 2)
        centerOfMass.x += vel.dx * dt
        centerOfMass.y += vel.dy * dt
        angle += omega * dt
        omega *= 0.997
        let d1 = dirVec
        base = CGPoint(x: centerOfMass.x - d1.dx * buddyLength / 2, y: centerOfMass.y - d1.dy * buddyLength / 2)
        vel.dx *= 0.985
        vel.dy *= 0.99

        if let hit = firstSurfaceCrossed(from: previousBase, to: base) {
            base = hit.point
            attachment = Attachment(windowID: hit.surface.windowID, side: hit.surface.side,
                                    offset: hit.offset, point: hit.point, normal: hit.surface.normal)
            kick(min(vel.length / 150, 10))
            state = .stuck
            vel = .zero
            omega = 0
        }
        if base.y < -2000 { reset() }     // fell off the world

        return Target(base: base, angle: angle, baseSpeed: 1, angleSpeed: 1)
    }

    /// The earliest surface crossed (from its outer side) by the segment `from`→`to`.
    private func firstSurfaceCrossed(from: CGPoint, to: CGPoint) -> (t: CGFloat, point: CGPoint, surface: Surface, offset: CGFloat)? {
        var hit: (t: CGFloat, point: CGPoint, surface: Surface, offset: CGFloat)?
        for s in surfaces {
            let distBefore = (from.x - s.a.x) * s.normal.dx + (from.y - s.a.y) * s.normal.dy
            let distAfter = (to.x - s.a.x) * s.normal.dx + (to.y - s.a.y) * s.normal.dy
            guard distBefore >= -0.5 && distAfter < 0 else { continue }
            let t = distBefore / max(distBefore - distAfter, 0.0001)
            let point = CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)
            let len = max(s.length, 0.001)
            let offset = ((point.x - s.a.x) * (s.b.x - s.a.x) + (point.y - s.a.y) * (s.b.y - s.a.y)) / len
            guard offset >= 0 && offset <= len else { continue }
            if hit == nil || t < hit!.t { hit = (t, point, s, offset) }
        }
        return hit
    }

    // MARK: Stuck

    /// Attached: follows its window's edge, or stays at a fixed point.
    private func stepStuck() -> Target {
        var target = Target(base: base, angle: angle)
        guard let a = attachment else { return target }

        guard let windowID = a.windowID else {
            target.base = a.point
            target.angle = nearestUprightAngle(forNormal: a.normal)
            target.baseSpeed = 0.4
            return target
        }
        guard let rect = world.windowRect(windowID), let side = a.side else {
            // The window is gone: fall again.
            attachment = nil
            state = .falling
            return target
        }
        let edge = Surface.outerEdge(of: rect, side: side, windowID: windowID)
        target.base = edge.point(at: min(a.offset, edge.length))
        target.angle = nearestUprightAngle(forNormal: edge.normal)
        target.baseSpeed = 0.6
        return target
    }
}

extension Buddy {
    /// Upright angle for a surface, reached by the shortest turn from the current angle.
    func nearestUprightAngle(forNormal n: CGVector) -> CGFloat {
        angle + wrapAngle(uprightAngle(forNormal: n) - angle)
    }
}

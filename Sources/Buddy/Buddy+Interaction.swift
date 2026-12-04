import Cocoa

// MARK: - Mouse interaction: grabbing, dragging, throwing

extension Buddy {
    /// Re-reads the world's surfaces at most every `interval` seconds.
    func refreshSurfaces(every interval: TimeInterval) {
        if Date().timeIntervalSince(lastSurfaceRefresh) < interval { return }
        lastSurfaceRefresh = Date()
        world.refreshDock()
        surfaces = world.surfaces()
    }

    /// The surface point the cursor would snap to, if any is within `snapDistance`.
    func snapCandidate(near cursor: CGPoint) -> (point: CGPoint, surface: Surface, offset: CGFloat)? {
        var best: (point: CGPoint, surface: Surface, offset: CGFloat, distance: CGFloat)?
        for s in surfaces {
            let c = s.closest(to: cursor)
            if c.distance < snapDistance && (best == nil || c.distance < best!.distance) {
                best = (c.point, s, c.offset, c.distance)
            }
        }
        return best.map { ($0.point, $0.surface, $0.offset) }
    }

    /// Mouse went down on the buddy.
    func grab() {
        state = .dragging
        lastMouse = NSEvent.mouseLocation
        mouseVel = .zero
        mouseSamples = [(CACurrentMediaTime(), lastMouse)]
        let d = dirVec
        grabDistance = max(6, min(buddyLength - 6, (lastMouse.x - base.x) * d.dx + (lastMouse.y - base.y) * d.dy))
        omega = Bool.random() ? 0.6 : -0.6
        cursorAccel = .zero
        lastMouseVel = .zero
        lastSurfaceRefresh = .distantPast
        refreshSurfaces(every: 0)
    }

    /// Mouse went up: stick to a nearby surface or throw the buddy.
    func release() {
        guard state == .dragging else { return }
        refreshSurfaces(every: 0)
        if let c = snapCandidate(near: NSEvent.mouseLocation) {
            attachment = Attachment(windowID: c.surface.windowID, side: c.surface.side,
                                    offset: c.offset, point: c.point, normal: c.surface.normal)
            state = .stuck
            omega = 0
        } else {
            attachment = nil
            throwBuddy()
        }
    }

    /// Starts free flight with the velocity and spin of the cursor at release.
    private func throwBuddy() {
        var v = recentCursorVelocity()
        var speed = v.length
        if speed < 120 { v = .zero; speed = 0 }

        // Throw strength grows with cursor speed: gentle drops stay gentle, fast flicks fly far.
        let gain = 0.4 + min(speed, 3000) / 4000
        v = CGVector(dx: v.dx * 0.85 + baseVel.dx * 0.15, dy: v.dy * 0.85 + baseVel.dy * 0.15)
        var vx = v.dx * gain, vy = v.dy * gain
        let magnitude = hypot(vx, vy)
        if magnitude > 1500 { vx *= 1500 / magnitude; vy *= 1500 / magnitude }
        vel = CGVector(dx: vx, dy: vy)

        let d = dirVec, lever = grabDistance - buddyLength / 2
        let lx = d.dx * lever, ly = d.dy * lever          // centre of mass -> grab point
        let extraSpin = 0.25 * (lx * v.dy - ly * v.dx) / (buddyLength * buddyLength / 12 + lever * lever)
        omega = max(-14, min(14, omega + extraSpin))
        // Free body: COM velocity = grab-point velocity + omega x (grab -> COM)
        vel.dx += omega * ly
        vel.dy += omega * -lx
        state = .falling
    }

    /// Cursor velocity over the last ~100 ms.
    private func recentCursorVelocity() -> CGVector {
        guard let first = mouseSamples.first, let last = mouseSamples.last, last.t - first.t > 0.02 else { return .zero }
        let dt = CGFloat(last.t - first.t)
        return CGVector(dx: (last.p.x - first.p.x) / dt, dy: (last.p.y - first.p.y) / dt)
    }

    /// Per-frame cursor tracking while dragging: smoothed velocity and a short position history.
    func trackCursor(now: CFTimeInterval, dt: CGFloat) {
        let m = NSEvent.mouseLocation
        let raw = CGVector(dx: (m.x - lastMouse.x) / dt, dy: (m.y - lastMouse.y) / dt)
        mouseVel = CGVector(dx: mouseVel.dx * 0.65 + raw.dx * 0.35, dy: mouseVel.dy * 0.65 + raw.dy * 0.35)
        lastMouse = m
        mouseSamples.append((now, m))
        mouseSamples.removeAll { now - $0.t > 0.12 }
    }
}

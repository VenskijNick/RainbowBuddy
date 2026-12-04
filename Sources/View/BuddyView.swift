import Cocoa

/// Draws the buddy: a rainbow-gradient ribbon with two balls at its base.
final class BuddyView: NSView {
    weak var buddy: Buddy?

    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { buddy?.grab() }
    override func mouseUp(with event: NSEvent) { buddy?.release() }

    /// Smooth outline of the body, sampled along its centre line.
    private struct Ribbon {
        var center: [CGPoint] = []
        var left: [CGPoint] = []
        var right: [CGPoint] = []
        var normals: [CGVector] = []
        var halfWidths: [CGFloat] = []

        var count: Int { center.count }

        /// Closed outline of the whole shaft.
        var path: CGPath {
            let p = CGMutablePath()
            p.move(to: left[0])
            for pt in left.dropFirst() { p.addLine(to: pt) }
            for pt in right.reversed() { p.addLine(to: pt) }
            p.closeSubpath()
            return p
        }

        /// Point offset sideways from the centre line at sample `i`, by a fraction `k` of its half width.
        func offsetPoint(_ i: Int, _ k: CGFloat) -> CGPoint {
            CGPoint(x: center[i].x + normals[i].dx * halfWidths[i] * k,
                    y: center[i].y + normals[i].dy * halfWidths[i] * k)
        }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let buddy = buddy, let ctx = NSGraphicsContext.current?.cgContext else { return }

        // Positions relative to this view (the window is centred on the buddy's base).
        let origin = CGPoint(x: buddy.base.x - windowSize / 2, y: buddy.base.y - windowSize / 2)
        let nodes = buddy.nodes.map { CGPoint(x: $0.x - origin.x, y: $0.y - origin.y) }
        let balls = buddy.balls.map { CGPoint(x: $0.x - origin.x, y: $0.y - origin.y) }

        let ribbon = makeRibbon(through: nodes)
        let shaft = ribbon.path
        let parts = ballPaths(at: balls) + [shaft]
        let gradient = makeRainbow()
        let gradientStart = CGPoint(x: nodes[0].x, y: nodes[0].y - 6)
        let gradientEnd = nodes.last!

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -3), blur: 7,
                      color: NSColor.black.withAlphaComponent(0.35).cgColor)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)

        drawOutlines(of: parts, in: ctx)
        fill(parts, with: gradient, from: gradientStart, to: gradientEnd, in: ctx)
        drawShading(on: shaft, ribbon: ribbon, in: ctx)
        drawBallHighlights(balls, buddy: buddy, in: ctx)

        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    // MARK: Shape

    /// Half width of the shaft at `t` (0 = base, 1 = tip): a gentle taper,
    /// a smooth swelling, then a rounded head.
    private func halfWidth(at t: CGFloat) -> CGFloat {
        let swellStart: CGFloat = 0.70, swellEnd: CGFloat = 0.82, peak: CGFloat = 16.5
        let taper = { (x: CGFloat) -> CGFloat in 12.6 - 1.4 * x }
        if t < swellStart { return taper(t) }
        if t < swellEnd {
            let u = (t - swellStart) / (swellEnd - swellStart)
            return taper(swellStart) + (peak - taper(swellStart)) * (u * u * (3 - 2 * u))
        }
        let u = (t - swellEnd) / (1 - swellEnd)
        return peak * sqrt(max(0, 1 - u * u))
    }

    /// Point at parameter `t` of the Catmull-Rom segment p1→p2.
    private func catmullRom(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, _ t: CGFloat) -> CGPoint {
        let t2 = t * t, t3 = t2 * t
        func f(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat {
            0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
        }
        return CGPoint(x: f(p0.x, p1.x, p2.x, p3.x), y: f(p0.y, p1.y, p2.y, p3.y))
    }

    /// Smooth centre line through the soft-body nodes, with the left/right edges of the shaft.
    private func makeRibbon(through pts: [CGPoint]) -> Ribbon {
        let samplesPerSegment = 10
        var center: [CGPoint] = []
        for j in 0..<(pts.count - 1) {
            let p0 = pts[max(j - 1, 0)], p1 = pts[j], p2 = pts[j + 1], p3 = pts[min(j + 2, pts.count - 1)]
            for s in 0..<samplesPerSegment {
                center.append(catmullRom(p0, p1, p2, p3, CGFloat(s) / CGFloat(samplesPerSegment)))
            }
        }
        center.append(pts.last!)

        var ribbon = Ribbon()
        ribbon.center = center
        let m = center.count
        for i in 0..<m {
            let before = center[max(i - 1, 0)], after = center[min(i + 1, m - 1)]
            var tx = after.x - before.x, ty = after.y - before.y
            let l = max(hypot(tx, ty), 0.001)
            tx /= l; ty /= l
            let nx = -ty, ny = tx
            let h = halfWidth(at: CGFloat(i) / CGFloat(m - 1))
            ribbon.left.append(CGPoint(x: center[i].x + nx * h, y: center[i].y + ny * h))
            ribbon.right.append(CGPoint(x: center[i].x - nx * h, y: center[i].y - ny * h))
            ribbon.normals.append(CGVector(dx: nx, dy: ny))
            ribbon.halfWidths.append(h)
        }
        return ribbon
    }

    private func ballPaths(at balls: [CGPoint]) -> [CGPath] {
        let radius: CGFloat = 14.5
        return balls.map {
            CGPath(ellipseIn: CGRect(x: $0.x - radius, y: $0.y - radius, width: 2 * radius, height: 2 * radius),
                   transform: nil)
        }
    }

    private func makeRainbow() -> CGGradient {
        let colors: [CGColor] = stride(from: 0.0, through: 0.78, by: 0.065).map {
            NSColor(hue: CGFloat($0), saturation: 0.85, brightness: 1.0, alpha: 1).cgColor
        }
        let locations: [CGFloat] = (0..<colors.count).map { CGFloat($0) / CGFloat(colors.count - 1) }
        return CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locations)!
    }

    // MARK: Layers

    /// Outlines of every part first, so the fills below hide the inner overlaps.
    private func drawOutlines(of parts: [CGPath], in ctx: CGContext) {
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(NSColor(white: 0.1, alpha: 0.55).cgColor)
        ctx.setLineWidth(3.2)
        for p in parts { ctx.addPath(p); ctx.strokePath() }
    }

    /// All fills with ONE gradient, so no seams or inner lines remain.
    private func fill(_ parts: [CGPath], with gradient: CGGradient, from start: CGPoint, to end: CGPoint, in ctx: CGContext) {
        for p in parts {
            ctx.saveGState()
            ctx.addPath(p)
            ctx.clip()
            ctx.drawLinearGradient(gradient, start: start, end: end,
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            ctx.restoreGState()
        }
    }

    /// Soft shadow and highlight stripes plus a glint near the head, clipped to the shaft.
    private func drawShading(on shaft: CGPath, ribbon: Ribbon, in ctx: CGContext) {
        let m = ribbon.count
        ctx.saveGState()
        ctx.addPath(shaft)
        ctx.clip()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let first = Int(CGFloat(m) * 0.05), last = Int(CGFloat(m) * 0.72)
        func strokeStripe(offset k: CGFloat, color: NSColor, width: CGFloat) {
            ctx.setStrokeColor(color.cgColor)
            ctx.setLineWidth(width)
            ctx.move(to: ribbon.offsetPoint(first, k))
            for i in first...last { ctx.addLine(to: ribbon.offsetPoint(i, k)) }
            ctx.strokePath()
        }
        strokeStripe(offset: -0.8, color: NSColor.black.withAlphaComponent(0.14), width: 9)
        strokeStripe(offset: 0.45, color: NSColor.white.withAlphaComponent(0.5), width: 4)

        let glint = Int(CGFloat(m) * 0.90)
        let g = ribbon.offsetPoint(glint, 6 / ribbon.halfWidths[glint])
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.55).cgColor)
        ctx.fillEllipse(in: CGRect(x: g.x - 3.5, y: g.y - 3.5, width: 7, height: 7))
        ctx.restoreGState()
    }

    private func drawBallHighlights(_ balls: [CGPoint], buddy: Buddy, in ctx: CGContext) {
        let d = buddy.dirVec, pr = buddy.perpVec
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.5).cgColor)
        for (j, c) in balls.enumerated() {
            let side: CGFloat = j == 0 ? -1 : 1
            let hx = c.x + pr.dx * side * 5 + d.dx * 4
            let hy = c.y + pr.dy * side * 5 + d.dy * 4
            ctx.fillEllipse(in: CGRect(x: hx - 3, y: hy - 3, width: 6, height: 6))
        }
    }
}

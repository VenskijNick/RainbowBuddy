import CoreGraphics
import Foundation

/// Which edge of a rectangle a surface is.
enum Side: Int {
    case top, left, right, bottom
}

/// A line segment the buddy can stick to.
struct Surface {
    var a: CGPoint
    var b: CGPoint
    /// Outward normal.
    var normal: CGVector
    /// Window the edge belongs to; nil for the Dock and screen edges.
    var windowID: CGWindowID?
    /// Which side of its window; nil for static surfaces.
    var side: Side?

    var length: CGFloat { hypot(b.x - a.x, b.y - a.y) }

    /// Point at `offset` points from `a` along the segment.
    func point(at offset: CGFloat) -> CGPoint {
        let len = max(length, 0.001)
        return CGPoint(x: a.x + (b.x - a.x) * offset / len,
                       y: a.y + (b.y - a.y) * offset / len)
    }

    /// Closest point to `p`, kept slightly away from the segment's ends.
    func closest(to p: CGPoint) -> (point: CGPoint, distance: CGFloat, offset: CGFloat) {
        let dx = b.x - a.x, dy = b.y - a.y
        let len = max(hypot(dx, dy), 0.001)
        let projection = ((p.x - a.x) * dx + (p.y - a.y) * dy) / len
        let inset = min(10, len / 2)
        let offset = min(max(projection, inset), len - inset)
        let pt = point(at: offset)
        return (pt, hypot(p.x - pt.x, p.y - pt.y), offset)
    }

    /// Edge of `rect` facing outwards on the given side.
    static func outerEdge(of rect: CGRect, side: Side, windowID: CGWindowID?) -> Surface {
        switch side {
        case .top:
            return Surface(a: CGPoint(x: rect.minX, y: rect.maxY), b: CGPoint(x: rect.maxX, y: rect.maxY),
                           normal: CGVector(dx: 0, dy: 1), windowID: windowID, side: side)
        case .left:
            return Surface(a: CGPoint(x: rect.minX, y: rect.minY), b: CGPoint(x: rect.minX, y: rect.maxY),
                           normal: CGVector(dx: -1, dy: 0), windowID: windowID, side: side)
        case .right:
            return Surface(a: CGPoint(x: rect.maxX, y: rect.minY), b: CGPoint(x: rect.maxX, y: rect.maxY),
                           normal: CGVector(dx: 1, dy: 0), windowID: windowID, side: side)
        case .bottom:
            return Surface(a: CGPoint(x: rect.minX, y: rect.minY), b: CGPoint(x: rect.maxX, y: rect.minY),
                           normal: CGVector(dx: 0, dy: -1), windowID: windowID, side: side)
        }
    }

    /// Inward-facing edges of a screen rectangle (the buddy stands on the inside).
    static func innerEdges(of rect: CGRect) -> [Surface] {
        [
            Surface(a: CGPoint(x: rect.minX, y: rect.minY), b: CGPoint(x: rect.maxX, y: rect.minY),
                    normal: CGVector(dx: 0, dy: 1), windowID: nil, side: nil),
            Surface(a: CGPoint(x: rect.minX, y: rect.minY), b: CGPoint(x: rect.minX, y: rect.maxY),
                    normal: CGVector(dx: 1, dy: 0), windowID: nil, side: nil),
            Surface(a: CGPoint(x: rect.maxX, y: rect.minY), b: CGPoint(x: rect.maxX, y: rect.maxY),
                    normal: CGVector(dx: -1, dy: 0), windowID: nil, side: nil),
            Surface(a: CGPoint(x: rect.minX, y: rect.maxY), b: CGPoint(x: rect.maxX, y: rect.maxY),
                    normal: CGVector(dx: 0, dy: -1), windowID: nil, side: nil),
        ]
    }
}

/// Wraps an angle into (-π, π].
func wrapAngle(_ angle: CGFloat) -> CGFloat {
    var x = angle
    while x > .pi { x -= 2 * .pi }
    while x < -.pi { x += 2 * .pi }
    return x
}

/// Rotation at which the buddy stands upright on a surface with this normal.
func uprightAngle(forNormal n: CGVector) -> CGFloat { atan2(-n.dx, n.dy) }

extension CGVector {
    static let zero = CGVector(dx: 0, dy: 0)
    var length: CGFloat { hypot(dx, dy) }
}

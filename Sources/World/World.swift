import Cocoa
import ApplicationServices

/// What the buddy can stick to: windows, Dock icons and screen edges.
final class World {
    private let primaryScreenHeight: CGFloat
    private var dockRects: [CGRect] = []
    private var lastDockRefresh = Date.distantPast

    init() { primaryScreenHeight = NSScreen.screens.first?.frame.height ?? 0 }

    // MARK: Coordinates

    /// Converts a rect from Quartz (top-left origin) to Cocoa (bottom-left origin) coordinates.
    private func toCocoa(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: primaryScreenHeight - r.maxY, width: r.width, height: r.height)
    }

    // MARK: Windows

    /// Visible, ordinary windows of other apps.
    func windows() -> [(id: CGWindowID, rect: CGRect)] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        let me = ProcessInfo.processInfo.processIdentifier
        var result: [(CGWindowID, CGRect)] = []
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  (w[kCGWindowOwnerPID as String] as? Int32) != me,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                  let id = w[kCGWindowNumber as String] as? UInt32,
                  let bounds = w[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { continue }
            if rect.width < 80 || rect.height < 50 { continue }
            result.append((id, toCocoa(rect)))
        }
        return result
    }

    /// Current frame of a window, or nil if it is gone or hidden.
    func windowRect(_ id: CGWindowID) -> CGRect? {
        guard let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]],
              let w = list.first, (w[kCGWindowIsOnscreen as String] as? Bool) == true,
              let bounds = w[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: bounds) else { return nil }
        return toCocoa(rect)
    }

    // MARK: Dock (Accessibility API)

    private func position(of e: AXUIElement) -> CGPoint? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXPositionAttribute as CFString, &raw) == .success,
              let raw = raw else { return nil }
        var p = CGPoint.zero
        return AXValueGetValue(raw as! AXValue, .cgPoint, &p) ? p : nil
    }

    private func size(of e: AXUIElement) -> CGSize? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &raw) == .success,
              let raw = raw else { return nil }
        var s = CGSize.zero
        return AXValueGetValue(raw as! AXValue, .cgSize, &s) ? s : nil
    }

    /// Re-reads the Dock icons' frames (at most once a second unless forced).
    /// Needs the Accessibility permission; without it the Dock is ignored.
    func refreshDock(force: Bool = false) {
        if !force && Date().timeIntervalSince(lastDockRefresh) < 1.0 { return }
        lastDockRefresh = Date()
        guard AXIsProcessTrusted(),
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            dockRects = []
            return
        }
        let dockElement = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(dockElement, 0.25)

        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(dockElement, kAXChildrenAttribute as CFString, &children) == .success,
              let lists = children as? [AXUIElement] else { return }

        var rects: [CGRect] = []
        for list in lists {
            var items: CFTypeRef?
            guard AXUIElementCopyAttributeValue(list, kAXChildrenAttribute as CFString, &items) == .success,
                  let icons = items as? [AXUIElement] else { continue }
            for icon in icons {
                if let p = position(of: icon), let s = size(of: icon), s.width > 10 {
                    rects.append(toCocoa(CGRect(origin: p, size: s)))
                }
            }
        }
        dockRects = rects
    }

    // MARK: Surfaces

    /// Every edge the buddy may land on.
    func surfaces() -> [Surface] {
        var result: [Surface] = []
        for (id, rect) in windows() {
            for side in [Side.top, .left, .right, .bottom] {
                result.append(.outerEdge(of: rect, side: side, windowID: id))
            }
        }
        for rect in dockRects {
            for side in [Side.top, .left, .right] {
                result.append(.outerEdge(of: rect, side: side, windowID: nil))
            }
        }
        for screen in NSScreen.screens {
            result += Surface.innerEdges(of: screen.frame)
            result += Surface.innerEdges(of: screen.visibleFrame)
        }
        return result
    }
}

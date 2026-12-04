import Cocoa

/// Borderless, click-through-to-nothing overlay window that hosts the buddy.
final class BuddyPanel: NSPanel {
    /// Lets the buddy sit half outside the screen (macOS would otherwise push it back in).
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
}

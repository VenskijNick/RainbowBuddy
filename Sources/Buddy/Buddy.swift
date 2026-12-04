import Cocoa

enum BuddyState {
    case dragging   // held by the cursor
    case falling    // free flight
    case stuck      // attached to a surface
}

/// Where the buddy is stuck: a window edge (followed as it moves) or a fixed point.
struct Attachment {
    var windowID: CGWindowID?
    var side: Side?
    var offset: CGFloat        // distance along the edge
    var point: CGPoint
    var normal: CGVector
}

/// Where one physics step wants the base and angle to go, and how fast.
struct Target {
    var base: CGPoint
    var angle: CGFloat
    var baseSpeed: CGFloat = 0.3    // fraction of the distance covered per step
    var angleSpeed: CGFloat = 0.25
}

/// The rainbow stick: owns the overlay window, the game loop and all state.
/// Behaviour lives in extensions: `Buddy+Interaction`, `Buddy+Physics`, `Buddy+SoftBody`.
final class Buddy: NSObject {
    static let nodeCount = 9
    static let physicsStep: CGFloat = 1.0 / 60.0

    let world = World()
    let panel: BuddyPanel
    let view: BuddyView

    // Rigid body
    var base = CGPoint.zero                  // bottom of the stick (where the balls are)
    var angle: CGFloat = 0
    var omega: CGFloat = 0                   // angular velocity, rad/s
    var vel = CGVector.zero
    var baseVel = CGVector.zero              // smoothed velocity of `base`
    var state: BuddyState = .falling
    var attachment: Attachment?

    // Soft body: a chain of nodes along the stick plus two balls at its base
    var nodes = [CGPoint](repeating: .zero, count: Buddy.nodeCount)
    var prevNodes = [CGPoint](repeating: .zero, count: Buddy.nodeCount)
    var balls = [CGPoint](repeating: .zero, count: 2)
    var prevBalls = [CGPoint](repeating: .zero, count: 2)

    // Surfaces
    var surfaces: [Surface] = []
    var lastSurfaceRefresh = Date.distantPast

    // Dragging
    var lastMouse = CGPoint.zero
    var mouseVel = CGVector.zero
    var grabDistance: CGFloat = buddyLength / 2   // where along the body the cursor holds it
    var cursorAccel = CGVector.zero               // smoothed cursor acceleration
    var lastMouseVel = CGVector.zero
    var mouseSamples: [(t: CFTimeInterval, p: CGPoint)] = []   // recent cursor positions

    // Game loop
    var lastFrameTime: CFTimeInterval = 0
    var accumulator: CGFloat = 0
    var fallbackTimer: Timer?

    /// Unit vector along the stick, from base to tip.
    var dirVec: CGVector { CGVector(dx: -sin(angle), dy: cos(angle)) }
    /// Unit vector across the stick.
    var perpVec: CGVector { CGVector(dx: cos(angle), dy: sin(angle)) }

    override init() {
        panel = BuddyPanel(contentRect: NSRect(x: 0, y: 0, width: windowSize, height: windowSize),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        view = BuddyView(frame: NSRect(x: 0, y: 0, width: windowSize, height: windowSize))
        super.init()
        configurePanel()
        reset()
        panel.orderFrontRegardless()
        startLoop()
    }

    private func configurePanel() {
        view.buddy = self
        panel.contentView = view
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
    }

    // MARK: Game loop

    private func startLoop() {
        lastFrameTime = CACurrentMediaTime()
        if #available(macOS 14.0, *) {
            let link = view.displayLink(target: self, selector: #selector(frame))
            link.add(to: .main, forMode: .common)
        } else {
            fallbackTimer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.frame() }
            RunLoop.main.add(fallbackTimer!, forMode: .common)
        }
    }

    /// Called once per display refresh; physics runs in fixed 1/60 s steps.
    @objc func frame() {
        let now = CACurrentMediaTime()
        let dt = CGFloat(min(now - lastFrameTime, 0.05))
        lastFrameTime = now
        if state == .dragging && dt > 0 { trackCursor(now: now, dt: dt) }

        accumulator += dt
        var steps = 0
        while accumulator >= Buddy.physicsStep && steps < 4 {
            tick()
            accumulator -= Buddy.physicsStep
            steps += 1
        }
        if steps == 4 { accumulator = 0 }   // too far behind: drop the backlog
    }

    /// Puts the buddy back at the top of the main screen.
    func reset() {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        base = CGPoint(x: screen.midX, y: screen.maxY - 20)
        angle = 0; omega = 0; vel = .zero
        state = .falling; attachment = nil
        resetChain()
        world.refreshDock(force: true)
    }
}

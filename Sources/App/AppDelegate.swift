import Cocoa
import ApplicationServices

/// Starts the buddy and provides the menu bar item.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var buddy: Buddy!
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        requestAccessibilityAccess()
        buddy = Buddy()
        setUpStatusItem()
    }

    /// Accessibility access lets the buddy find Dock icons; it works without it.
    private func requestAccessibilityAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "🌈"

        let menu = NSMenu()
        let reset = NSMenuItem(title: "Вернуть наверх", action: #selector(resetBuddy), keyEquivalent: "r")
        reset.target = self
        let quit = NSMenuItem(title: "Выйти", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(reset)
        menu.addItem(.separator())
        menu.addItem(quit)
        statusItem.menu = menu
    }

    @objc private func resetBuddy() { buddy.reset() }
}

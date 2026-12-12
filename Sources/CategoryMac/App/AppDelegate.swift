import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Owns the launcher window, the global hotkey and the app lifecycle.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = LauncherStore()
    private var window: NSWindow!
    private var hotKey: HotKey?
    private var escapeMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make(showLauncher: #selector(showLauncher))
        window = makeWindow()
        store.onRequestHide = { [weak self] in self?.hide() }

        hotKey = HotKey(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey)) { [weak self] in
            self?.toggle()
        }
        if hotKey?.isRegistered != true {
            Log.app.error("⌥Space is already used by another app; the global shortcut is unavailable")
        }

        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == UInt16(kVK_Escape) else { return event }
            // Local monitors run on the main thread.
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.window.isKeyWindow else { return false }
                self.store.handleEscape()
                return true
            }
            return handled ? nil : event
        }

        show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey?.unregister()
        if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
    }

    /// Clicking the Dock icon brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return false
    }

    /// Closing the window keeps the app running, so the hotkey still works.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidResignActive(_ notification: Notification) {
        guard store.hideOnDeactivate,
              window.isVisible,
              !window.styleMask.contains(.fullScreen) else { return }
        hide()
    }

    // MARK: - Showing and hiding

    private var isOnScreen: Bool {
        window.isVisible && !window.isMiniaturized && !NSApp.isHidden
    }

    private func toggle() {
        if NSApp.isActive && isOnScreen { hide() } else { show() }
    }

    private func show() {
        if !isOnScreen { store.prepareForPresentation() }
        NSApp.unhide(nil)
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// Hides the app, which returns focus to whatever was active before.
    private func hide() {
        NSApp.hide(nil)
    }

    @objc private func showLauncher() { show() }

    // MARK: - Window

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: Self.defaultFrame(),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "CategoryMac"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.minSize = NSSize(width: 520, height: 420)
        window.collectionBehavior = [.fullScreenPrimary]
        window.tabbingMode = .disallowed
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("LauncherWindow") // Remember size and position.
        window.contentView = NSHostingView(rootView: LauncherView(store: store))
        return window
    }

    private static func defaultFrame() -> NSRect {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = min(1180, screen.width * 0.85)
        let height = min(820, screen.height * 0.85)
        return NSRect(x: screen.midX - width / 2, y: screen.midY - height / 2, width: width, height: height)
    }
}

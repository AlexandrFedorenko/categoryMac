import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

/// Owns the windows, the global hotkey, keyboard handling and the app lifecycle.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private lazy var store = LauncherStore(settings: settings)
    private var window: NSWindow!
    private var settingsWindow: NSWindow?
    private var hotKey: HotKey?
    private var keyMonitor: Any?
    private var subscriptions = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make(
            showLauncher: #selector(showLauncher),
            showSettings: #selector(showSettings(_:))
        )
        window = makeWindow()
        store.onRequestHide = { [weak self] in self?.hide() }

        hotKey = HotKey { [weak self] in self?.toggle() }
        // Re-register whenever the shortcut changes; suspend it while a new one is recorded.
        settings.$shortcut
            .combineLatest(settings.$isRecordingShortcut)
            .sink { [weak self] shortcut, isRecording in
                MainActor.assumeIsolated { self?.updateHotKey(shortcut, isRecording: isRecording) }
            }
            .store(in: &subscriptions)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = Int(event.keyCode)
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            let handled = MainActor.assumeIsolated {
                self?.handleKey(keyCode, modifiers: modifiers) ?? false
            }
            return handled ? nil : event
        }

        show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey?.invalidate()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    }

    /// Clicking the Dock icon brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return false
    }

    /// Closing the window keeps the app running, so the hotkey still works.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidResignActive(_ notification: Notification) {
        guard settings.hideOnDeactivate,
              window.isVisible,
              !window.styleMask.contains(.fullScreen) else { return }
        hide()
    }

    // MARK: - Showing and hiding

    private var isOnScreen: Bool {
        window.isVisible && !window.isMiniaturized && !NSApp.isHidden
    }

    private func toggle() {
        if NSApp.isActive && isOnScreen && window.isKeyWindow { hide() } else { show() }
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

    @objc func showSettings(_ sender: Any?) {
        let settingsWindow = self.settingsWindow ?? makeSettingsWindow()
        self.settingsWindow = settingsWindow
        NSApp.activate()
        settingsWindow.makeKeyAndOrderFront(nil)
    }

    // MARK: - Keyboard

    /// Arrow keys, Return, Escape and ⌘⌫ in the launcher window.
    private func handleKey(_ keyCode: Int, modifiers: NSEvent.ModifierFlags) -> Bool {
        guard window.isKeyWindow, window.attachedSheet == nil else { return false }
        // ⌘⌫ moves the selected app to the Trash, like in Finder. While searching it edits the text.
        if keyCode == kVK_Delete, modifiers == .command {
            guard store.search.isEmpty, !store.isEditingFolderName, store.selection != nil else { return false }
            store.requestTrashForSelection()
            return true
        }
        guard modifiers.subtracting(.shift).isEmpty else { return false }
        switch keyCode {
        case kVK_Escape:
            store.handleEscape()
            return true
        case kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow:
            guard !store.isEditingFolderName else { return false }
            let direction: MoveDirection = switch keyCode {
            case kVK_LeftArrow: .left
            case kVK_RightArrow: .right
            case kVK_UpArrow: .up
            default: .down
            }
            store.moveSelection(direction)
            return true
        case kVK_Return, kVK_ANSI_KeypadEnter:
            guard !store.isEditingFolderName else { return false }
            store.activateSelection()
            return true
        default:
            return false
        }
    }

    private func updateHotKey(_ shortcut: Shortcut?, isRecording: Bool) {
        guard let hotKey else { return }
        let registered = hotKey.register(isRecording ? nil : shortcut)
        guard !isRecording else { return }
        settings.isShortcutUnavailable = !registered
        if !registered, let shortcut {
            Log.app.error("Shortcut \(shortcut.displayString, privacy: .public) is used by another app")
        }
    }

    // MARK: - Windows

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

    private func makeSettingsWindow() -> NSWindow {
        let hostingView = NSHostingView(rootView: SettingsView(settings: settings, store: store))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: hostingView.fittingSize),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = String(localized: "Settings")
        window.contentView = hostingView
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.center()
        return window
    }

    private static func defaultFrame() -> NSRect {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = min(1180, screen.width * 0.85)
        let height = min(820, screen.height * 0.85)
        return NSRect(x: screen.midX - width / 2, y: screen.midY - height / 2, width: width, height: height)
    }
}

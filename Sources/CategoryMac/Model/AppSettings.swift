import Foundation
import ServiceManagement

/// User preferences, persisted in `UserDefaults`.
@MainActor
final class AppSettings: ObservableObject {
    /// Hide the window after launching an app, like Launchpad did.
    @Published var hideAfterLaunch: Bool {
        didSet { defaults.set(hideAfterLaunch, forKey: Key.hideAfterLaunch) }
    }

    /// Hide the window when another app becomes active.
    @Published var hideOnDeactivate: Bool {
        didSet { defaults.set(hideOnDeactivate, forKey: Key.hideOnDeactivate) }
    }

    /// The global shortcut that shows and hides the launcher; `nil` turns it off.
    @Published var shortcut: Shortcut? {
        didSet { saveShortcut() }
    }

    /// `true` while the shortcut recorder waits for a key press; the hotkey is suspended meanwhile.
    @Published var isRecordingShortcut = false

    /// `true` when the system refused the shortcut because another app already uses it.
    @Published var isShortcutUnavailable = false

    private enum Key {
        static let hideAfterLaunch = "hideAfterLaunch"
        static let hideOnDeactivate = "hideOnDeactivate"
        static let shortcut = "shortcut"
        static let shortcutDisabled = "shortcutDisabled"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hideAfterLaunch = defaults.object(forKey: Key.hideAfterLaunch) as? Bool ?? true
        hideOnDeactivate = defaults.bool(forKey: Key.hideOnDeactivate)
        if defaults.bool(forKey: Key.shortcutDisabled) {
            shortcut = nil
        } else if let data = defaults.data(forKey: Key.shortcut),
                  let saved = try? JSONDecoder().decode(Shortcut.self, from: data) {
            shortcut = saved
        } else {
            shortcut = .default
        }
    }

    /// Whether macOS opens CategoryMac at login. Backed by `SMAppService`, not `UserDefaults`.
    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                Log.app.error("Cannot change login item: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func saveShortcut() {
        defaults.set(shortcut == nil, forKey: Key.shortcutDisabled)
        if let shortcut, let data = try? JSONEncoder().encode(shortcut) {
            defaults.set(data, forKey: Key.shortcut)
        }
    }
}

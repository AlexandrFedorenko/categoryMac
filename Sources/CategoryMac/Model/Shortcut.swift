import AppKit
import Carbon.HIToolbox

/// A global keyboard shortcut, stored in the form `RegisterEventHotKey` expects.
struct Shortcut: Codable, Equatable, Sendable {
    /// Virtual key code, such as `kVK_Space`.
    var keyCode: UInt32
    /// Carbon modifier flags (`cmdKey`, `optionKey`, `controlKey`, `shiftKey`).
    var modifiers: UInt32
    /// Label of an ordinary key as typed on the user's keyboard layout, e.g. "K".
    var character: String

    static let `default` = Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey), character: " ")

    init(keyCode: UInt32, modifiers: UInt32, character: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.character = character
    }

    /// Creates a shortcut from a key press. Returns `nil` unless the press includes ⌘, ⌥ or ⌃
    /// (or is a function key), because a bare letter would hijack normal typing everywhere.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var carbon: UInt32 = 0
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }

        let keyCode = UInt32(event.keyCode)
        let hasPrimaryModifier = carbon & UInt32(cmdKey | optionKey | controlKey) != 0
        guard hasPrimaryModifier || Self.functionKeyCodes.contains(Int(keyCode)) else { return nil }

        self.init(
            keyCode: keyCode,
            modifiers: carbon,
            character: (event.charactersIgnoringModifiers ?? "").uppercased()
        )
    }

    /// Human-readable form, e.g. "⌥Space" or "⌃⌘K".
    var displayString: String {
        modifierSymbols + keyLabel
    }

    private var modifierSymbols: String {
        var symbols = ""
        if modifiers & UInt32(controlKey) != 0 { symbols += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { symbols += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { symbols += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { symbols += "⌘" }
        return symbols
    }

    private var keyLabel: String {
        let code = Int(keyCode)
        if code == kVK_Space { return String(localized: "Space") }
        if let symbol = Self.specialKeySymbols[code] { return symbol }
        if let index = Self.functionKeyCodes.firstIndex(of: code) { return "F\(index + 1)" }
        return character.isEmpty ? "#\(keyCode)" : character
    }

    private static let specialKeySymbols: [Int: String] = [
        kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    ]

    /// F1…F20, in order.
    private static let functionKeyCodes: [Int] = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]
}

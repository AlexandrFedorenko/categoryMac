import Carbon.HIToolbox

/// A system-wide keyboard shortcut registered through the Carbon Event Manager.
///
/// `RegisterEventHotKey` needs no Accessibility or Input Monitoring permission, unlike
/// event taps. Only one `HotKey` may exist at a time.
@MainActor
final class HotKey {
    /// The Carbon callback is a C function pointer and cannot capture context.
    private static var handler: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    init(handler: @escaping () -> Void) {
        precondition(Self.handler == nil, "Only one HotKey is supported")
        Self.handler = handler

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            // Carbon delivers hotkey events on the main thread.
            MainActor.assumeIsolated { HotKey.handler?() }
            return noErr
        }, 1, &eventType, nil, &eventHandlerRef)
    }

    /// Registers `shortcut`, replacing the previous one; `nil` turns the hotkey off.
    /// - Returns: `false` if another app already owns the shortcut.
    @discardableResult
    func register(_ shortcut: Shortcut?) -> Bool {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        guard let shortcut else { return true }

        let id = EventHotKeyID(signature: OSType(0x4354_4D43), id: 1) // 'CTMC'
        let status = RegisterEventHotKey(
            shortcut.keyCode, shortcut.modifiers, id, GetApplicationEventTarget(), 0, &hotKeyRef
        )
        return status == noErr
    }

    /// Unregisters the hotkey and removes the event handler.
    func invalidate() {
        register(nil)
        if let eventHandlerRef { RemoveEventHandler(eventHandlerRef) }
        eventHandlerRef = nil
        Self.handler = nil
    }
}

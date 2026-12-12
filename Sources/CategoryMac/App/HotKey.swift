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

    /// `false` if another app already owns the same shortcut.
    private(set) var isRegistered = false

    /// - Parameters:
    ///   - keyCode: A virtual key code such as `kVK_Space`.
    ///   - modifiers: Carbon modifier flags such as `optionKey | cmdKey`.
    init(keyCode: UInt32, modifiers: UInt32, handler: @escaping () -> Void) {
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

        let id = EventHotKeyID(signature: OSType(0x4354_4D43), id: 1) // 'CTMC'
        let status = RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &hotKeyRef)
        isRegistered = status == noErr
    }

    /// Releases the shortcut. The hotkey normally lives as long as the app.
    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let eventHandlerRef { RemoveEventHandler(eventHandlerRef) }
        hotKeyRef = nil
        eventHandlerRef = nil
        isRegistered = false
        Self.handler = nil
    }
}

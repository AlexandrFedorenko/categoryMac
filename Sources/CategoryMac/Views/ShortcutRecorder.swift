import AppKit
import Carbon.HIToolbox
import SwiftUI

/// A control that shows the global shortcut and records a new one on click.
struct ShortcutRecorder: View {
    @ObservedObject var settings: AppSettings
    @State private var monitor: Any?

    private var isRecording: Bool { settings.isRecordingShortcut }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: toggleRecording) {
                Text(label)
                    .monospacedDigit()
                    .frame(minWidth: 120)
            }
            .foregroundStyle(isRecording ? Color.accentColor : .primary)

            if !isRecording {
                if settings.shortcut != nil {
                    Button { settings.shortcut = nil } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.borderless)
                    .help("Clear Shortcut")
                    .accessibilityLabel("Clear Shortcut")
                }
                if settings.shortcut != .default {
                    Button("Restore Default") { settings.shortcut = .default }
                }
            }
        }
        .onDisappear(perform: stopRecording)
    }

    private var label: String {
        if isRecording { return String(localized: "Type Shortcut…") }
        return settings.shortcut?.displayString ?? String(localized: "None")
    }

    private func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        settings.isRecordingShortcut = true
        let settings = self.settings
        let stop = stopRecording
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated {
                if event.keyCode == UInt16(kVK_Escape) {
                    stop()
                } else if let shortcut = Shortcut(event: event) {
                    settings.shortcut = shortcut
                    stop()
                } else {
                    NSSound.beep() // Needs ⌘, ⌥ or ⌃.
                }
            }
            return nil
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        settings.isRecordingShortcut = false
    }
}

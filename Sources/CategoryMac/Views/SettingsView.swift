import SwiftUI

/// The Settings window (⌘,).
struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var store: LauncherStore
    @State private var isConfirmingDeleteAll = false

    var body: some View {
        Form {
            Section("General") {
                Toggle("Launch at Login", isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.launchAtLogin = $0 }
                ))
                Toggle("Hide Window After Opening an App", isOn: $settings.hideAfterLaunch)
                Toggle("Hide Window When Switching to Another App", isOn: $settings.hideOnDeactivate)
            }

            Section {
                LabeledContent("Show or Hide CategoryMac") {
                    ShortcutRecorder(settings: settings)
                }
                if settings.isShortcutUnavailable {
                    Label(
                        "This shortcut is used by another app. Choose a different one.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(.orange)
                }
            } header: {
                Text("Keyboard Shortcut")
            } footer: {
                Text("Click the shortcut, then press a new key combination with ⌘, ⌥ or ⌃. Press Esc to cancel.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Layout") {
                LabeledContent("Sort Alphabetically") {
                    Button("Sort", action: store.sortAlphabetically)
                }
                LabeledContent("Delete All Folders") {
                    Button("Delete…", role: .destructive) { isConfirmingDeleteAll = true }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
        .confirmationDialog("Delete all folders?", isPresented: $isConfirmingDeleteAll) {
            Button("Delete All Folders", role: .destructive, action: store.deleteAllFolders)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Apps return to the main grid. This can’t be undone.")
        }
    }
}

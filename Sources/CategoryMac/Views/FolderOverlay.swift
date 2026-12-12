import SwiftUI

/// An open folder: editable name and its apps. Drag apps to reorder them, or outside the
/// panel to take them out.
struct FolderOverlay: View {
    @ObservedObject var store: LauncherStore
    let folder: Folder

    @FocusState private var isNameFocused: Bool
    @State private var isOutsideDropTarget = false

    private let panelShape = RoundedRectangle(cornerRadius: 26)

    var body: some View {
        ZStack {
            Color.black.opacity(isOutsideDropTarget ? 0.45 : 0.35)
                .ignoresSafeArea()
                .onTapGesture { store.closeFolder() }
                .onDrop(
                    of: [.launcherItem],
                    delegate: BackgroundDropDelegate(store: store, isTargeted: $isOutsideDropTarget)
                )

            panel
        }
        .onAppear(perform: focusNameIfRequested)
        .onChange(of: store.folderPendingRename) { focusNameIfRequested() }
        .onChange(of: isNameFocused) { _, focused in store.isEditingFolderName = focused }
        .onDisappear { store.isEditingFolderName = false }
    }

    private var panel: some View {
        VStack(spacing: 18) {
            TextField("Folder Name", text: Binding(
                get: { store.folder(id: folder.id)?.name ?? folder.name },
                set: { store.rename(folder.id, to: $0) }
            ))
            .textFieldStyle(.plain)
            .font(.system(size: 26, weight: .semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .focused($isNameFocused)
            .onSubmit { isNameFocused = false }

            let apps = store.apps(in: folder)
            if apps.isEmpty {
                Text("Drag apps here\nor use “Move to Folder” in the context menu")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(40)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(columns: GridMetrics.columns, spacing: 22) {
                            ForEach(apps) { app in
                                AppTile(store: store, app: app, dropContext: .folder(folder.id))
                                    .id(GridItemID.app(app.id))
                            }
                        }
                        .reportColumnCount { store.folderGridColumns = $0 }
                        .padding(.horizontal, 10)
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxHeight: 520)
                    .onChange(of: store.selection) { _, selection in
                        if let selection { withAnimation { proxy.scrollTo(selection) } }
                    }
                }
            }
        }
        .padding(28)
        .frame(maxWidth: 760)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            panelShape
                .fill(.regularMaterial)
                .overlay(panelShape.fill(Color.black.opacity(0.25)))
                .overlay(panelShape.stroke(.white.opacity(0.12)))
        )
        .contentShape(panelShape)
        .onTapGesture {} // Swallow clicks so they don't reach the dimmed background.
        .environment(\.colorScheme, .dark)
        .padding(60)
    }

    private func focusNameIfRequested() {
        guard store.folderPendingRename == folder.id else { return }
        isNameFocused = true
        store.folderPendingRename = nil
    }
}

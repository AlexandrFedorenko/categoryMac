import SwiftUI

/// A folder in the main grid: a 3×3 preview of its apps. Click to open, drop apps onto it.
struct FolderTile: View {
    @ObservedObject var store: LauncherStore
    let folder: Folder

    @State private var isHovering = false
    @State private var isDropTarget = false

    private static let previewIconSize: CGFloat = 18
    private static let previewColumns = Array(
        repeating: GridItem(.fixed(previewIconSize), spacing: 4),
        count: 3
    )

    var body: some View {
        VStack(spacing: 6) {
            preview
                .scaleEffect(isDropTarget ? 1.12 : 1)
            TileLabel(text: displayName, weight: .medium)
        }
        .frame(width: GridMetrics.tileWidth)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(isHovering ? 0.12 : 0)))
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture(perform: open)
        .dropDestination(for: String.self) { ids, _ in
            ids.forEach { store.move($0, to: folder.id) }
            return true
        } isTargeted: { isDropTarget = $0 }
        .animation(.easeOut(duration: 0.12), value: isDropTarget)
        .contextMenu {
            Button("Open", action: open)
            Button("Rename") {
                store.folderPendingRename = folder.id
                open()
            }
            Divider()
            Button("Delete Folder (Apps Stay)", role: .destructive) {
                store.deleteFolder(folder.id)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Folder \(displayName)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
    }

    private var displayName: String {
        folder.name.isEmpty ? String(localized: "Untitled") : folder.name
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18)
                .fill(.white.opacity(isDropTarget ? 0.4 : 0.2))
            LazyVGrid(columns: Self.previewColumns, spacing: 4) {
                ForEach(store.apps(in: folder).prefix(9)) { app in
                    Image(nsImage: IconCache.shared.icon(for: app.url))
                        .resizable()
                        .frame(width: Self.previewIconSize, height: Self.previewIconSize)
                }
            }
            .padding(10)
        }
        .frame(width: GridMetrics.iconSize, height: GridMetrics.iconSize)
    }

    private func open() {
        store.openFolderID = folder.id
    }
}

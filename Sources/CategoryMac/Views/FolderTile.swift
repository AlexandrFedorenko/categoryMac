import SwiftUI

/// A folder in the main grid: a 3×3 preview of its apps. Click to open, drag to rearrange,
/// drop apps onto it to add them.
struct FolderTile: View {
    @ObservedObject var store: LauncherStore
    let folder: Folder

    @State private var isHovering = false
    @State private var dropZone: DropZone?

    private static let previewIconSize: CGFloat = 18
    private static let previewColumns = Array(
        repeating: GridItem(.fixed(previewIconSize), spacing: 4),
        count: 3
    )

    private var item: GridItemID { .folder(folder.id) }
    private var isSelected: Bool { store.selection == item }

    var body: some View {
        VStack(spacing: 6) {
            preview
                .scaleEffect(dropZone == .into ? 1.12 : 1)
            TileLabel(text: displayName, weight: .medium)
        }
        .frame(width: GridMetrics.tileWidth)
        .padding(.vertical, 6)
        .tileBackground(isHovering: isHovering, isSelected: isSelected, isDropTarget: false)
        .dropIndicator(dropZone)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture(perform: open)
        .launcherDraggable(item, store: store) { preview }
        .modifier(TileDropTarget(store: store, target: item, context: .topLevel, zone: $dropZone))
        .animation(.easeOut(duration: 0.12), value: dropZone)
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
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { open() }
    }

    private var displayName: String {
        folder.name.isEmpty ? String(localized: "Untitled") : folder.name
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18)
                .fill(.white.opacity(dropZone == .into ? 0.4 : 0.2))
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
        store.openFolder(folder.id)
    }
}

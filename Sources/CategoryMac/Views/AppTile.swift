import SwiftUI

/// An app icon with its name. Click to launch, drag to rearrange (or to the Trash in the Dock),
/// right-click for more.
struct AppTile: View {
    @ObservedObject var store: LauncherStore
    let app: AppItem
    /// The grid this tile is in; `nil` for search results, which can't be rearranged.
    let dropContext: DropContext?

    @State private var isHovering = false
    @State private var dropZone: DropZone?

    private var item: GridItemID { .app(app.id) }
    private var isSelected: Bool { store.selection == item }

    var body: some View {
        VStack(spacing: 6) {
            icon
                .scaleEffect(dropZone == .into ? 1.12 : 1)
            TileLabel(text: app.name)
        }
        .frame(width: GridMetrics.tileWidth)
        .padding(.vertical, 6)
        .tileBackground(isHovering: isHovering, isSelected: isSelected, isDropTarget: dropZone == .into)
        .dropIndicator(dropZone)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        // Click to launch; drag to rearrange or onto the Trash in the Dock.
        .overlay(AppDragSource(store: store, app: app) { store.launch(app) })
        .modifier(TileDropTarget(store: store, target: item, context: dropContext, zone: $dropZone))
        .animation(.easeOut(duration: 0.12), value: dropZone)
        .contextMenu { contextMenu }
        .help(app.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.name)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { store.launch(app) }
    }

    private var icon: some View {
        Image(nsImage: IconCache.shared.icon(for: app.url))
            .resizable()
            .interpolation(.high)
            .frame(width: GridMetrics.iconSize, height: GridMetrics.iconSize)
    }

    @ViewBuilder
    private var contextMenu: some View {
        let currentFolder = store.folder(containing: app.id)
        Button("Open") { store.launch(app) }
        Menu("Move to Folder") {
            ForEach(store.sortedFolders.filter { $0.id != currentFolder?.id }) { folder in
                Button(folder.name) { store.move(app.id, to: folder.id) }
            }
            Divider()
            Button("New Folder…") { store.createFolder(with: [app.id], replacing: item) }
        }
        if currentFolder != nil {
            Button("Remove from Folder") { store.removeFromFolder(app.id) }
        }
        Divider()
        Button("Show in Finder") { store.revealInFinder(app) }
        Divider()
        Button("Move to Trash", role: .destructive) { store.requestTrash(app) }
            .disabled(!store.canTrash(app))
    }
}

/// Attaches `TileDropDelegate` when the tile is in a grid that accepts drops.
struct TileDropTarget: ViewModifier {
    let store: LauncherStore
    let target: GridItemID
    let context: DropContext?
    @Binding var zone: DropZone?

    func body(content: Content) -> some View {
        if let context {
            content.onDrop(
                of: [.launcherItem],
                delegate: TileDropDelegate(store: store, target: target, context: context, zone: $zone)
            )
        } else {
            content
        }
    }
}

/// Two-line caption under a tile.
struct TileLabel: View {
    let text: String
    var weight: Font.Weight = .regular

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: weight))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .frame(height: 30, alignment: .top)
    }
}

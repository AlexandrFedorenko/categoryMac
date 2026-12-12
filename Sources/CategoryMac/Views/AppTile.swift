import SwiftUI

/// An app icon with its name. Click to launch, drag to move, right-click for more.
struct AppTile: View {
    @ObservedObject var store: LauncherStore
    let app: AppItem
    /// Tiles inside an open folder don't accept drops (folders don't nest).
    let isInFolder: Bool
    var isHighlighted = false

    @State private var isHovering = false
    @State private var isDropTarget = false

    var body: some View {
        VStack(spacing: 6) {
            icon
                .scaleEffect(isDropTarget ? 1.12 : 1)
            TileLabel(text: app.name)
        }
        .frame(width: GridMetrics.tileWidth)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(.white.opacity(backgroundOpacity))
        )
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture { store.launch(app) }
        .draggable(app.id) { icon }
        .dropDestination(for: String.self) { ids, _ in
            guard !isInFolder, let dragged = ids.first, dragged != app.id else { return false }
            store.combine(dragged, onto: app.id)
            return true
        } isTargeted: { isDropTarget = $0 && !isInFolder }
        .animation(.easeOut(duration: 0.12), value: isDropTarget)
        .contextMenu { contextMenu }
        .help(app.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { store.launch(app) }
    }

    private var icon: some View {
        Image(nsImage: IconCache.shared.icon(for: app.url))
            .resizable()
            .interpolation(.high)
            .frame(width: GridMetrics.iconSize, height: GridMetrics.iconSize)
    }

    private var backgroundOpacity: Double {
        if isDropTarget { return 0.25 }
        return isHovering || isHighlighted ? 0.12 : 0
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
            Button("New Folder…") { store.createFolder(with: [app.id]) }
        }
        if currentFolder != nil {
            Button("Remove from Folder") { store.removeFromFolder(app.id) }
        }
        Divider()
        Button("Show in Finder") { store.revealInFinder(app) }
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

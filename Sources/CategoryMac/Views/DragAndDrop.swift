import SwiftUI
import UniformTypeIdentifiers

/// Drop handling for a tile. The outer parts of the tile insert before or after it; the
/// middle groups the items (when that is allowed), like Launchpad.
struct TileDropDelegate: DropDelegate {
    let store: LauncherStore
    let target: GridItemID
    let context: DropContext
    @Binding var zone: DropZone?

    /// Fraction of the tile width on each side that means "insert" rather than "group".
    private static let edgeFraction: CGFloat = 0.28

    func validateDrop(info: DropInfo) -> Bool {
        guard let dragged = store.draggedItem else { return false }
        return dragged != target && info.hasItemsConforming(to: [.launcherItem])
    }

    func dropEntered(info: DropInfo) {
        zone = zone(at: info.location)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        zone = zone(at: info.location)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        zone = nil
    }

    func performDrop(info: DropInfo) -> Bool {
        let finalZone = zone(at: info.location)
        zone = nil
        guard let dragged = store.draggedItem else { return false }
        store.drop(dragged, onto: target, zone: finalZone, in: context)
        store.endDrag()
        return true
    }

    private func zone(at location: CGPoint) -> DropZone {
        let x = location.x / GridMetrics.tileWidth
        if let dragged = store.draggedItem, store.canDrop(dragged, into: target, in: context) {
            if x < Self.edgeFraction { return .before }
            if x > 1 - Self.edgeFraction { return .after }
            return .into
        }
        return x < 0.5 ? .before : .after
    }
}

/// Drop handling for empty space: takes an app out of its folder.
struct BackgroundDropDelegate: DropDelegate {
    let store: LauncherStore
    @Binding var isTargeted: Bool

    func validateDrop(info: DropInfo) -> Bool {
        store.draggedItem != nil && info.hasItemsConforming(to: [.launcherItem])
    }

    func dropEntered(info: DropInfo) { isTargeted = true }
    func dropExited(info: DropInfo) { isTargeted = false }

    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        guard let dragged = store.draggedItem else { return false }
        store.dropOnBackground(dragged)
        store.endDrag()
        return true
    }
}

extension View {
    /// Makes a tile draggable inside the launcher.
    func launcherDraggable(_ item: GridItemID, store: LauncherStore, preview: @escaping () -> some View) -> some View {
        onDrag {
            store.beginDrag(item)
            let payload = Data(item.rawValue.utf8)
            let provider = NSItemProvider()
            provider.registerDataRepresentation(
                forTypeIdentifier: UTType.launcherItem.identifier,
                visibility: .ownProcess
            ) { completion in
                completion(payload, nil)
                return nil
            }
            return provider
        } preview: {
            preview()
        }
    }

    /// Shows where a dragged item will land: a bar before or after the tile.
    func dropIndicator(_ zone: DropZone?) -> some View {
        overlay(alignment: .leading) {
            if zone == .before { DropIndicatorBar(offset: -1) }
        }
        .overlay(alignment: .trailing) {
            if zone == .after { DropIndicatorBar(offset: 1) }
        }
    }
}

private struct DropIndicatorBar: View {
    /// -1 to sit in the gap before the tile, +1 for the gap after it.
    let offset: CGFloat

    var body: some View {
        Capsule()
            .fill(Color.accentColor)
            .frame(width: 4, height: GridMetrics.iconSize)
            .offset(x: offset * (GridMetrics.tileSpacing / 2 + 2))
            .allowsHitTesting(false)
    }
}

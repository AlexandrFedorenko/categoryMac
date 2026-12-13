import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Click and drag handling for an app tile, done in AppKit so the drag can carry the app's
/// file and reach the Trash in the Dock, like dragging an app out of Finder.
///
/// Inside the window the drag works as before (rearranging, folders). Outside it the only
/// operation offered is "delete": the Dock's Trash accepts it, while Finder windows and the
/// desktop refuse it, so an app can't be copied or moved somewhere by accident.
struct AppDragSource: NSViewRepresentable {
    let store: LauncherStore
    let app: AppItem
    let onTap: () -> Void

    func makeNSView(context: Context) -> DragSourceView {
        let view = DragSourceView()
        view.setAccessibilityElement(false)
        update(view)
        return view
    }

    func updateNSView(_ view: DragSourceView, context: Context) {
        update(view)
    }

    private func update(_ view: DragSourceView) {
        view.store = store
        view.app = app
        view.onTap = onTap
    }
}

final class DragSourceView: NSView, NSDraggingSource {
    var store: LauncherStore?
    var app: AppItem?
    var onTap: (() -> Void)?

    private var mouseDownLocation: NSPoint?
    private var isDragging = false

    /// Only plain left-button clicks land here; right clicks (context menu), scrolling and
    /// everything else fall through to SwiftUI.
    override func hitTest(_ point: NSPoint) -> NSView? {
        switch NSApp.currentEvent?.type {
        case .leftMouseDown, .leftMouseDragged, .leftMouseUp:
            if NSApp.currentEvent?.modifierFlags.contains(.control) == true { return nil }
            return super.hitTest(point)
        default:
            return nil
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        mouseDownLocation = event.locationInWindow
        isDragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isDragging, let start = mouseDownLocation, let store, let app else { return }
        let distance = hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y)
        guard distance > 4 else { return }
        isDragging = true

        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setData(Data(GridItemID.app(app.id).rawValue.utf8), forType: .launcherItem)
        if store.canTrash(app) {
            pasteboardItem.setString(app.url.absoluteString, forType: .fileURL)
        }

        let size = GridMetrics.iconSize
        let local = convert(event.locationInWindow, from: nil)
        let frame = NSRect(x: local.x - size / 2, y: local.y - size / 2, width: size, height: size)
        let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
        draggingItem.setDraggingFrame(frame, contents: IconCache.shared.icon(for: app.url))

        store.beginDrag(.app(app.id))
        let session = beginDraggingSession(with: [draggingItem], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    override func mouseUp(with event: NSEvent) {
        defer { mouseDownLocation = nil }
        if !isDragging, mouseDownLocation != nil { onTap?() }
    }

    // MARK: NSDraggingSource

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        switch context {
        case .withinApplication:
            return .move
        default:
            guard let store, let app, store.canTrash(app) else { return [] }
            return .delete
        }
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        isDragging = false
        mouseDownLocation = nil
        guard let store else { return }
        store.endDrag()
        if operation == .delete, let app {
            store.trashDroppedOnDock(app)
        }
    }
}

extension NSPasteboard.PasteboardType {
    static let launcherItem = NSPasteboard.PasteboardType(UTType.launcherItem.identifier)
}

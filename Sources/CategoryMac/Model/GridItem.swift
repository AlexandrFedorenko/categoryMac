import Foundation
import UniformTypeIdentifiers

/// Identifies anything that can sit in the grid: an app or a folder.
enum GridItemID: Hashable, Sendable {
    case app(String)
    case folder(UUID)

    private static let appPrefix = "app:"
    private static let folderPrefix = "folder:"

    /// String form used for persistence and drag-and-drop payloads.
    var rawValue: String {
        switch self {
        case .app(let id): Self.appPrefix + id
        case .folder(let id): Self.folderPrefix + id.uuidString
        }
    }

    init?(rawValue: String) {
        if rawValue.hasPrefix(Self.appPrefix) {
            self = .app(String(rawValue.dropFirst(Self.appPrefix.count)))
        } else if rawValue.hasPrefix(Self.folderPrefix),
                  let id = UUID(uuidString: String(rawValue.dropFirst(Self.folderPrefix.count))) {
            self = .folder(id)
        } else {
            return nil
        }
    }
}

/// A resolved item of the main grid.
enum GridEntry: Identifiable, Equatable {
    case app(AppItem)
    case folder(Folder)

    var id: GridItemID {
        switch self {
        case .app(let app): .app(app.id)
        case .folder(let folder): .folder(folder.id)
        }
    }
}

/// Where an item is dropped relative to the tile under the pointer.
enum DropZone: Equatable {
    /// Insert before the tile.
    case before
    /// Insert after the tile.
    case after
    /// Onto the tile: creates a folder from two apps, or adds an app to a folder.
    case into
}

/// Which grid a drop happens in.
enum DropContext: Equatable {
    case topLevel
    case folder(UUID)
}

/// Movement of the keyboard selection.
enum MoveDirection {
    case left, right, up, down
}

extension UTType {
    /// Drag payload for items dragged inside the launcher. Declared in Info.plist and visible
    /// only to this process, so text dragged in from other apps is never mistaken for an item.
    static let launcherItem = UTType(exportedAs: "io.github.alexandrfedorenko.categorymac.item", conformingTo: .data)
}

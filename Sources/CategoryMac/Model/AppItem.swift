import Foundation

/// An installed application bundle discovered on disk.
struct AppItem: Identifiable, Hashable, Sendable {
    /// Stable identifier: the bundle identifier, or the bundle path when the app has none.
    let id: String
    /// Localized display name, without the `.app` extension.
    let name: String
    /// Location of the `.app` bundle.
    let url: URL
    /// Human-readable category derived from `LSApplicationCategoryType`, if any.
    let category: String?
}

/// A user-defined folder that groups applications.
struct Folder: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var name: String
    /// Identifiers of the apps in this folder (see `AppItem.id`).
    var appIDs: [String]
}

/// Everything the user arranged by hand. Persisted as JSON by `LayoutStorage`.
struct Layout: Codable, Equatable, Sendable {
    var folders: [Folder] = []
}

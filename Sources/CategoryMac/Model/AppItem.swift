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
    /// Identifiers of the apps in this folder (see `AppItem.id`), in display order.
    var appIDs: [String]
}

/// Everything the user arranged by hand. Persisted as JSON by `LayoutStorage`.
struct Layout: Equatable, Sendable {
    var folders: [Folder] = []
    /// Custom order of the main grid. Empty means the default: folders, then apps, by name.
    /// Items missing from this list (such as newly installed apps) are appended in default order.
    var order: [GridItemID] = []
}

extension Layout: Codable {
    private enum CodingKeys: String, CodingKey {
        case folders, order
    }

    /// Decodes leniently: files written by older versions have no `order`, and unknown order
    /// entries are skipped rather than making the whole file unreadable.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        folders = try container.decodeIfPresent([Folder].self, forKey: .folders) ?? []
        let rawOrder = try container.decodeIfPresent([String].self, forKey: .order) ?? []
        order = rawOrder.compactMap(GridItemID.init(rawValue:))
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(folders, forKey: .folders)
        try container.encode(order.map(\.rawValue), forKey: .order)
    }
}

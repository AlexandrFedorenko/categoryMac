import AppKit

/// Single source of truth for the launcher: installed apps, the user's layout, search,
/// keyboard selection and drag-and-drop.
///
/// Every change to `layout` is persisted immediately through `LayoutStorage`.
@MainActor
final class LauncherStore: ObservableObject {
    typealias Scanner = @Sendable () -> [AppItem]

    // MARK: State

    @Published private(set) var apps: [AppItem] = [] {
        didSet { appsByID = Dictionary(apps.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }) }
    }

    @Published private(set) var layout: Layout {
        didSet {
            rebuildFolderIndex()
            persist()
        }
    }

    @Published var search = "" {
        didSet { searchDidChange() }
    }

    /// The folder currently shown as an overlay.
    @Published private(set) var openFolderID: UUID?
    /// A folder whose name field should receive focus when it opens (just created or "Rename").
    @Published var folderPendingRename: UUID?
    /// Changes every time the window is presented, so the view can refocus the search field.
    @Published private(set) var presentationID = UUID()
    /// The item highlighted for keyboard navigation.
    @Published var selection: GridItemID?

    /// Number of columns currently shown, reported by the views for arrow-key navigation.
    var gridColumns = 1
    var folderGridColumns = 1
    /// `true` while the folder name field has focus; arrow keys and Return then edit text.
    var isEditingFolderName = false
    /// The item being dragged inside the launcher, set when a drag starts.
    private(set) var draggedItem: GridItemID?
    /// An app waiting for the user to confirm moving it to the Trash.
    @Published var appPendingTrash: AppItem?
    /// Why the last attempt to move an app to the Trash failed.
    @Published var trashError: String?

    let settings: AppSettings
    /// Called when the store wants the window hidden (after launching an app, on Escape).
    var onRequestHide: (() -> Void)?
    /// Opens an application. Replaceable in tests.
    var openApplication: @MainActor (AppItem) -> Void = LauncherStore.openWithWorkspace
    /// Moves an application to the Trash. Replaceable in tests.
    var trashApplication: @MainActor (AppItem) async throws -> Void = { try await AppTrash.trash($0) }
    /// Whether an application may be moved to the Trash. Replaceable in tests.
    var canTrashApplication: (AppItem) -> Bool = AppTrash.canTrash

    var folders: [Folder] { layout.folders }

    // MARK: Private

    private let storage: LayoutStorage
    private let scanner: Scanner
    private var appsByID: [String: AppItem] = [:]
    /// App identifier → identifier of the folder that contains it.
    private var folderByApp: [String: UUID] = [:]
    private var scanTask: Task<Void, Never>?

    init(
        storage: LayoutStorage = .default,
        settings: AppSettings,
        scanner: @escaping Scanner = { AppScanner.scan() }
    ) {
        self.storage = storage
        self.settings = settings
        self.scanner = scanner
        layout = storage.load() // observers don't run in init: nothing is re-saved
        rebuildFolderIndex()
    }

    // MARK: - Loading

    /// Rescans installed apps in the background. Overlapping requests are coalesced.
    func reload() {
        scanTask?.cancel()
        scanTask = Task { await refresh() }
    }

    /// Rescans installed apps and waits for the result.
    func refresh() async {
        let scanner = self.scanner
        let scanned = await Task.detached(priority: .userInitiated) { scanner() }.value
        guard !Task.isCancelled else { return }
        if scanned != apps { apps = scanned }
    }

    /// Resets transient UI state before the window is shown.
    func prepareForPresentation() {
        search = ""
        openFolderID = nil
        folderPendingRename = nil
        selection = nil
        presentationID = UUID()
        reload()
    }

    // MARK: - Queries

    /// The main grid in display order.
    var topLevelEntries: [GridEntry] {
        entries(for: layout)
    }

    var sortedFolders: [Folder] {
        Self.sortedByName(folders)
    }

    /// Apps that are not in any folder, by name.
    var unfiledApps: [AppItem] {
        apps.filter { folderByApp[$0.id] == nil }
    }

    /// Installed apps of a folder in the user's order. Apps that are no longer installed are
    /// skipped but kept in the layout, so they reappear if the app (or its disk) comes back.
    func apps(in folder: Folder) -> [AppItem] {
        folder.appIDs.compactMap { appsByID[$0] }
    }

    /// Apps matching the search text by name, category or folder name.
    /// Names that start with the query come first.
    var searchResults: [AppItem] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }

        let matches = apps.filter { app in
            app.name.localizedCaseInsensitiveContains(query)
                || app.category?.localizedCaseInsensitiveContains(query) == true
                || folder(containing: app.id)?.name.localizedCaseInsensitiveContains(query) == true
        }
        return matches.sorted { a, b in
            let aPrefix = a.name.range(of: query, options: [.caseInsensitive, .anchored]) != nil
            let bPrefix = b.name.range(of: query, options: [.caseInsensitive, .anchored]) != nil
            if aPrefix != bPrefix { return aPrefix }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    func folder(id: UUID?) -> Folder? {
        guard let id else { return nil }
        return folders.first { $0.id == id }
    }

    func folder(containing appID: String) -> Folder? {
        folder(id: folderByApp[appID])
    }

    // MARK: - Launching and folders on screen

    func launch(_ app: AppItem) {
        openApplication(app)
        if settings.hideAfterLaunch { onRequestHide?() }
    }

    func revealInFinder(_ app: AppItem) {
        NSWorkspace.shared.activateFileViewerSelecting([app.url])
    }

    // MARK: - Trash

    func canTrash(_ app: AppItem) -> Bool {
        canTrashApplication(app)
    }

    /// Asks for confirmation before moving an app to the Trash.
    func requestTrash(_ app: AppItem) {
        guard canTrash(app) else { return }
        appPendingTrash = app
    }

    /// ⌘⌫: move the selected app to the Trash (after confirmation).
    func requestTrashForSelection() {
        guard case .app(let appID)? = selection, let app = appsByID[appID] else { return }
        requestTrash(app)
    }

    /// Moves the confirmed app to the Trash. The app keeps its place in the layout, so it
    /// returns to the same folder if it is put back from the Trash.
    func confirmTrash() async {
        guard let app = appPendingTrash else { return }
        appPendingTrash = nil
        await moveToTrash(app)
    }

    /// An app dragged onto the Trash in the Dock goes there right away, as in Finder.
    func trashDroppedOnDock(_ app: AppItem) {
        guard canTrash(app) else { return }
        Task { await moveToTrash(app) }
    }

    func moveToTrash(_ app: AppItem) async {
        do {
            try await trashApplication(app)
        } catch is CancellationError {
            return
        } catch {
            trashError = error.localizedDescription
            return
        }
        if selection == .app(app.id) { selection = nil }
        apps.removeAll { $0.id == app.id }
        reload()
    }

    func openFolder(_ folderID: UUID, selectingFirstApp: Bool = false) {
        guard let folder = folder(id: folderID) else { return }
        openFolderID = folderID
        selection = selectingFirstApp ? apps(in: folder).first.map { .app($0.id) } : nil
    }

    /// Closes the open folder. With `selectingFolder`, the keyboard selection returns to it.
    func closeFolder(selectingFolder: Bool = false) {
        guard let folderID = openFolderID else { return }
        openFolderID = nil
        selection = selectingFolder ? .folder(folderID) : nil
    }

    // MARK: - Keyboard

    /// Items reachable with the arrow keys in what is currently on screen.
    var navigableItems: [GridItemID] {
        if let folder = folder(id: openFolderID) {
            return apps(in: folder).map { .app($0.id) }
        }
        if !search.isEmpty {
            return searchResults.map { .app($0.id) }
        }
        return topLevelEntries.map(\.id)
    }

    func moveSelection(_ direction: MoveDirection) {
        let items = navigableItems
        guard !items.isEmpty else { return }
        guard let current = selection, let index = items.firstIndex(of: current) else {
            selection = items.first
            return
        }

        let columns = max(1, openFolderID == nil ? gridColumns : folderGridColumns)
        let target = switch direction {
        case .left: index - 1
        case .right: index + 1
        case .up: index - columns
        case .down: index + columns
        }

        if items.indices.contains(target) {
            selection = items[target]
        } else if direction == .down, index / columns < (items.count - 1) / columns {
            selection = items.last // Moving down into a shorter last row.
        }
    }

    /// Return: open the selected app or folder, or the first search result.
    func activateSelection() {
        let item = selection ?? (search.isEmpty ? nil : navigableItems.first)
        switch item {
        case .app(let appID):
            if let app = appsByID[appID] { launch(app) }
        case .folder(let folderID):
            openFolder(folderID, selectingFirstApp: true)
        case nil:
            break
        }
    }

    /// Escape closes the open folder, then clears the search, then hides the window.
    func handleEscape() {
        if openFolderID != nil {
            closeFolder(selectingFolder: true)
        } else if !search.isEmpty {
            search = ""
        } else {
            onRequestHide?()
        }
    }

    // MARK: - Drag and drop

    func beginDrag(_ item: GridItemID) {
        draggedItem = item
    }

    func endDrag() {
        draggedItem = nil
    }

    /// Whether dropping `item` onto the middle of `target` would group them.
    func canDrop(_ item: GridItemID, into target: GridItemID, in context: DropContext) -> Bool {
        guard context == .topLevel, item != target, case .app = item else { return false }
        return true
    }

    func drop(_ item: GridItemID, onto target: GridItemID, zone: DropZone, in context: DropContext) {
        switch context {
        case .topLevel:
            if zone == .into {
                guard case .app(let appID) = item else { return }
                switch target {
                case .app(let targetAppID): combine(appID, onto: targetAppID)
                case .folder(let folderID): move(appID, to: folderID)
                }
            } else {
                place(item, relativeTo: target, after: zone == .after)
            }
        case .folder(let folderID):
            guard case .app(let appID) = item, case .app(let targetAppID) = target else { return }
            place(appID, inFolder: folderID, relativeTo: targetAppID, after: zone == .after)
        }
    }

    /// Dropping on empty space takes an app out of its folder.
    func dropOnBackground(_ item: GridItemID) {
        if case .app(let appID) = item { removeFromFolder(appID) }
    }

    // MARK: - Editing the layout

    /// Moves an app to the end of a folder, taking it out of any other folder.
    func move(_ appID: String, to folderID: UUID) {
        guard isInstalled(appID), folder(id: folderID) != nil, folderByApp[appID] != folderID else { return }
        var updated = layout
        let source = Self.detach(appID, from: &updated.folders)
        guard let index = updated.folders.firstIndex(where: { $0.id == folderID }) else { return }
        updated.folders[index].appIDs.append(appID)
        Self.removeIfEmpty(source, in: &updated)
        commit(updated)
    }

    /// Takes an app out of its folder. A folder left empty this way is deleted.
    func removeFromFolder(_ appID: String) {
        guard folderByApp[appID] != nil else { return }
        var updated = layout
        let source = Self.detach(appID, from: &updated.folders)
        Self.removeIfEmpty(source, in: &updated)
        commit(updated)
    }

    /// Dropping one app onto another creates a folder with both, in the target's place.
    func combine(_ draggedID: String, onto targetID: String) {
        guard draggedID != targetID, isInstalled(draggedID), isInstalled(targetID) else { return }
        if let existing = folderByApp[targetID] {
            move(draggedID, to: existing)
        } else {
            createFolder(with: [targetID, draggedID], replacing: .app(targetID))
        }
    }

    /// Creates a folder (possibly empty), opens it and asks for a name.
    /// The suggested name is the category of the first app, or "New Folder".
    ///
    /// - Parameter slot: A main-grid item whose position the new folder takes.
    @discardableResult
    func createFolder(with appIDs: [String] = [], replacing slot: GridItemID? = nil) -> UUID {
        let ids = appIDs.filter(isInstalled)
        var updated = layout
        if !updated.order.isEmpty {
            updated.order = entries(for: updated).map(\.id) // Keep everyone else in place.
        }
        let sources = ids.compactMap { Self.detach($0, from: &updated.folders) }
        let suggested = ids.lazy.compactMap { self.appsByID[$0]?.category }.first
            ?? String(localized: "New Folder")
        let folder = Folder(name: Self.uniqueName(suggested, among: updated.folders), appIDs: ids)
        updated.folders.append(folder)
        if let slot, let index = updated.order.firstIndex(of: slot) {
            updated.order[index] = .folder(folder.id)
        }
        Set(sources).forEach { Self.removeIfEmpty($0, in: &updated) }
        commit(updated)

        folderPendingRename = folder.id
        openFolder(folder.id)
        return folder.id
    }

    func rename(_ folderID: UUID, to name: String) {
        guard let index = folders.firstIndex(where: { $0.id == folderID }),
              folders[index].name != name else { return }
        layout.folders[index].name = name
    }

    /// Deletes a folder. Its apps return to the main grid.
    func deleteFolder(_ folderID: UUID) {
        var updated = layout
        updated.folders.removeAll { $0.id == folderID }
        updated.order.removeAll { $0 == .folder(folderID) }
        commit(updated)
    }

    func deleteAllFolders() {
        commit(Layout())
    }

    /// Sorts every app that is not in a folder by its App Store category. Apps join an existing
    /// folder with the same name; a new folder is created only for two or more apps.
    func autoCategorize() {
        var updated = layout
        let categorized = unfiledApps.filter { $0.category != nil }
        let groups = Dictionary(grouping: categorized, by: { $0.category ?? "" })
        for (category, apps) in groups.sorted(by: { $0.key < $1.key }) {
            let ids = apps.map(\.id)
            if let index = updated.folders.firstIndex(where: { $0.name == category }) {
                updated.folders[index].appIDs.append(contentsOf: ids)
            } else if ids.count >= 2 {
                updated.folders.append(Folder(name: category, appIDs: ids))
            }
        }
        commit(updated)
    }

    /// Drops the custom order: the main grid and every folder go back to alphabetical order.
    func sortAlphabetically() {
        var updated = layout
        updated.order = []
        for index in updated.folders.indices {
            updated.folders[index].appIDs.sort { a, b in
                switch (appsByID[a], appsByID[b]) {
                case let (appA?, appB?): appA.name.localizedStandardCompare(appB.name) == .orderedAscending
                case (.some, nil): true // Uninstalled apps go last.
                default: false
                }
            }
        }
        commit(updated)
    }

    // MARK: - Helpers

    private func searchDidChange() {
        if !search.isEmpty { openFolderID = nil }
        // Like Spotlight: the best match is selected, so Return opens it.
        selection = searchResults.first.map { .app($0.id) }
    }

    /// Moves an item in the main grid next to `target`. An app dragged out of a folder leaves it.
    private func place(_ item: GridItemID, relativeTo target: GridItemID, after: Bool) {
        guard item != target, exists(item) else { return }
        var updated = layout
        if case .app(let appID) = item {
            let source = Self.detach(appID, from: &updated.folders)
            Self.removeIfEmpty(source, in: &updated)
        }
        var order = entries(for: updated).map(\.id)
        order.removeAll { $0 == item }
        guard let index = order.firstIndex(of: target) else { return }
        order.insert(item, at: after ? index + 1 : index)
        updated.order = order
        commit(updated)
    }

    /// Moves an app next to another app inside a folder, adding it to that folder if needed.
    private func place(_ appID: String, inFolder folderID: UUID, relativeTo targetAppID: String, after: Bool) {
        guard appID != targetAppID, isInstalled(appID) else { return }
        var updated = layout
        let source = Self.detach(appID, from: &updated.folders)
        guard let folderIndex = updated.folders.firstIndex(where: { $0.id == folderID }) else { return }
        var ids = updated.folders[folderIndex].appIDs
        let targetIndex = ids.firstIndex(of: targetAppID) ?? ids.count
        ids.insert(appID, at: min(after ? targetIndex + 1 : targetIndex, ids.count))
        updated.folders[folderIndex].appIDs = ids
        if source != folderID { Self.removeIfEmpty(source, in: &updated) }
        commit(updated)
    }

    /// Resolves the main grid for a layout: the saved order first, then everything else
    /// (folders, then apps, by name).
    private func entries(for layout: Layout) -> [GridEntry] {
        let filed = Set(layout.folders.flatMap(\.appIDs))
        let foldersByID = Dictionary(layout.folders.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [GridEntry] = []
        var seen = Set<GridItemID>()

        func add(_ entry: GridEntry) {
            if seen.insert(entry.id).inserted { result.append(entry) }
        }

        for id in layout.order {
            switch id {
            case .folder(let folderID):
                if let folder = foldersByID[folderID] { add(.folder(folder)) }
            case .app(let appID):
                if !filed.contains(appID), let app = appsByID[appID] { add(.app(app)) }
            }
        }
        Self.sortedByName(layout.folders).forEach { add(.folder($0)) }
        apps.filter { !filed.contains($0.id) }.forEach { add(.app($0)) }
        return result
    }

    private func exists(_ item: GridItemID) -> Bool {
        switch item {
        case .app(let appID): isInstalled(appID)
        case .folder(let folderID): folder(id: folderID) != nil
        }
    }

    private func isInstalled(_ appID: String) -> Bool {
        appsByID[appID] != nil
    }

    private func commit(_ updated: Layout) {
        guard updated != layout else { return }
        layout = updated
        if let open = openFolderID, folder(id: open) == nil { openFolderID = nil }
    }

    private func rebuildFolderIndex() {
        var index: [String: UUID] = [:]
        for folder in layout.folders {
            for appID in folder.appIDs { index[appID] = folder.id }
        }
        folderByApp = index
    }

    private func persist() {
        do {
            try storage.save(layout)
        } catch {
            Log.storage.error("Cannot save layout: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func openWithWorkspace(_ app: AppItem) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        let name = app.name
        NSWorkspace.shared.openApplication(at: app.url, configuration: configuration) { _, error in
            if let error {
                Log.app.error("Cannot open \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Removes an app from every folder and returns the folder it was in.
    private static func detach(_ appID: String, from folders: inout [Folder]) -> UUID? {
        var source: UUID?
        for index in folders.indices where folders[index].appIDs.contains(appID) {
            folders[index].appIDs.removeAll { $0 == appID }
            source = folders[index].id
        }
        return source
    }

    private static func removeIfEmpty(_ folderID: UUID?, in layout: inout Layout) {
        guard let folderID, layout.folders.contains(where: { $0.id == folderID && $0.appIDs.isEmpty }) else { return }
        layout.folders.removeAll { $0.id == folderID }
        layout.order.removeAll { $0 == .folder(folderID) }
    }

    private static func sortedByName(_ folders: [Folder]) -> [Folder] {
        folders.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func uniqueName(_ base: String, among folders: [Folder]) -> String {
        let taken = Set(folders.map(\.name))
        guard taken.contains(base) else { return base }
        var number = 2
        while taken.contains("\(base) \(number)") { number += 1 }
        return "\(base) \(number)"
    }
}

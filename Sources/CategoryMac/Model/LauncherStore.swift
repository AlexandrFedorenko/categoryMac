import AppKit
import ServiceManagement

/// Single source of truth for the launcher: installed apps, folders, search and preferences.
///
/// Every change to `folders` is persisted immediately through `LayoutStorage`.
@MainActor
final class LauncherStore: ObservableObject {
    typealias Scanner = @Sendable () -> [AppItem]

    // MARK: State

    @Published private(set) var apps: [AppItem] = [] {
        didSet { appsByID = Dictionary(apps.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }) }
    }

    @Published private(set) var folders: [Folder] = [] {
        didSet {
            rebuildFolderIndex()
            persist()
        }
    }

    @Published var search = "" {
        didSet { if !search.isEmpty { openFolderID = nil } }
    }

    /// The folder currently shown as an overlay.
    @Published var openFolderID: UUID?
    /// A folder whose name field should receive focus when it opens (just created or "Rename").
    @Published var folderPendingRename: UUID?
    /// Changes every time the window is presented, so the view can refocus the search field.
    @Published private(set) var presentationID = UUID()

    // MARK: Preferences

    @Published var hideAfterLaunch: Bool {
        didSet { defaults.set(hideAfterLaunch, forKey: DefaultsKey.hideAfterLaunch) }
    }

    @Published var hideOnDeactivate: Bool {
        didSet { defaults.set(hideOnDeactivate, forKey: DefaultsKey.hideOnDeactivate) }
    }

    /// Called when the store wants the window hidden (after launching an app, on Escape).
    var onRequestHide: (() -> Void)?

    // MARK: Private

    private enum DefaultsKey {
        static let hideAfterLaunch = "hideAfterLaunch"
        static let hideOnDeactivate = "hideOnDeactivate"
    }

    private let storage: LayoutStorage
    private let scanner: Scanner
    private let defaults: UserDefaults
    private var appsByID: [String: AppItem] = [:]
    /// App identifier → identifier of the folder that contains it.
    private var folderByApp: [String: UUID] = [:]
    private var scanTask: Task<Void, Never>?

    init(
        storage: LayoutStorage = .default,
        defaults: UserDefaults = .standard,
        scanner: @escaping Scanner = { AppScanner.scan() }
    ) {
        self.storage = storage
        self.scanner = scanner
        self.defaults = defaults
        hideAfterLaunch = defaults.object(forKey: DefaultsKey.hideAfterLaunch) as? Bool ?? true
        hideOnDeactivate = defaults.bool(forKey: DefaultsKey.hideOnDeactivate)
        folders = storage.load().folders // observers don't run in init: nothing is re-saved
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
        presentationID = UUID()
        reload()
    }

    // MARK: - Queries

    var sortedFolders: [Folder] {
        folders.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Apps that are not in any folder.
    var unfiledApps: [AppItem] {
        apps.filter { folderByApp[$0.id] == nil }
    }

    /// Installed apps of a folder, sorted by name. Apps that are no longer installed are skipped
    /// but kept in the layout, so they reappear if the app (or its disk) comes back.
    func apps(in folder: Folder) -> [AppItem] {
        folder.appIDs.compactMap { appsByID[$0] }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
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

    // MARK: - Launching

    func launch(_ app: AppItem) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        let name = app.name
        NSWorkspace.shared.openApplication(at: app.url, configuration: configuration) { _, error in
            if let error {
                Log.app.error("Cannot open \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        if hideAfterLaunch { onRequestHide?() }
    }

    func launchFirstSearchResult() {
        if let first = searchResults.first { launch(first) }
    }

    func revealInFinder(_ app: AppItem) {
        NSWorkspace.shared.activateFileViewerSelecting([app.url])
    }

    // MARK: - Editing folders

    /// Moves an app into a folder, taking it out of any other folder.
    func move(_ appID: String, to folderID: UUID) {
        guard isInstalled(appID), folder(id: folderID) != nil else { return }
        var updated = folders
        let source = Self.detach(appID, from: &updated)
        guard source != folderID, let index = updated.firstIndex(where: { $0.id == folderID }) else { return }
        updated[index].appIDs.append(appID)
        Self.removeIfEmpty(source, in: &updated)
        commit(updated)
    }

    /// Takes an app out of its folder. A folder left empty this way is deleted.
    func removeFromFolder(_ appID: String) {
        guard folderByApp[appID] != nil else { return }
        var updated = folders
        let source = Self.detach(appID, from: &updated)
        Self.removeIfEmpty(source, in: &updated)
        commit(updated)
    }

    /// Dropping one app onto another creates a folder with both, like Launchpad did.
    func combine(_ draggedID: String, onto targetID: String) {
        guard draggedID != targetID, isInstalled(draggedID), isInstalled(targetID) else { return }
        if let existing = folderByApp[targetID] {
            move(draggedID, to: existing)
        } else {
            createFolder(with: [targetID, draggedID])
        }
    }

    /// Creates a folder (possibly empty), opens it and asks for a name.
    /// The suggested name is the category of the first app, or "New Folder".
    @discardableResult
    func createFolder(with appIDs: [String] = []) -> UUID {
        let ids = appIDs.filter(isInstalled)
        var updated = folders
        let sources = ids.compactMap { Self.detach($0, from: &updated) }
        let suggested = ids.lazy.compactMap { self.appsByID[$0]?.category }.first ?? String(localized: "New Folder")
        let folder = Folder(name: Self.uniqueName(suggested, among: updated), appIDs: ids)
        updated.append(folder)
        Set(sources).forEach { Self.removeIfEmpty($0, in: &updated) }
        commit(updated)

        folderPendingRename = folder.id
        openFolderID = folder.id
        return folder.id
    }

    func rename(_ folderID: UUID, to name: String) {
        guard let index = folders.firstIndex(where: { $0.id == folderID }),
              folders[index].name != name else { return }
        folders[index].name = name
    }

    /// Deletes a folder. Its apps return to the main grid.
    func deleteFolder(_ folderID: UUID) {
        folders.removeAll { $0.id == folderID }
        if openFolderID == folderID { openFolderID = nil }
    }

    func deleteAllFolders() {
        folders = []
        openFolderID = nil
    }

    /// Sorts every app that is not in a folder by its App Store category. Apps join an existing
    /// folder with the same name; a new folder is created only for two or more apps.
    func autoCategorize() {
        var updated = folders
        let groups = Dictionary(grouping: unfiledApps.filter { $0.category != nil }, by: { $0.category! })
        for (category, apps) in groups.sorted(by: { $0.key < $1.key }) {
            let ids = apps.map(\.id)
            if let index = updated.firstIndex(where: { $0.name == category }) {
                updated[index].appIDs.append(contentsOf: ids)
            } else if ids.count >= 2 {
                updated.append(Folder(name: category, appIDs: ids))
            }
        }
        commit(updated)
    }

    /// Escape closes the open folder, then clears the search, then hides the window.
    func handleEscape() {
        if openFolderID != nil {
            openFolderID = nil
        } else if !search.isEmpty {
            search = ""
        } else {
            onRequestHide?()
        }
    }

    // MARK: - Launch at login

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                Log.app.error("Cannot change login item: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - Helpers

    private func isInstalled(_ appID: String) -> Bool {
        appsByID[appID] != nil
    }

    private func commit(_ updated: [Folder]) {
        guard updated != folders else { return }
        folders = updated
        if let open = openFolderID, folder(id: open) == nil { openFolderID = nil }
    }

    private func rebuildFolderIndex() {
        var index: [String: UUID] = [:]
        for folder in folders {
            for appID in folder.appIDs { index[appID] = folder.id }
        }
        folderByApp = index
    }

    private func persist() {
        do {
            try storage.save(Layout(folders: folders))
        } catch {
            Log.storage.error("Cannot save layout: \(error.localizedDescription, privacy: .public)")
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

    private static func removeIfEmpty(_ folderID: UUID?, in folders: inout [Folder]) {
        guard let folderID else { return }
        folders.removeAll { $0.id == folderID && $0.appIDs.isEmpty }
    }

    static func uniqueName(_ base: String, among folders: [Folder]) -> String {
        let taken = Set(folders.map(\.name))
        guard taken.contains(base) else { return base }
        var number = 2
        while taken.contains("\(base) \(number)") { number += 1 }
        return "\(base) \(number)"
    }
}

import AppKit
import ServiceManagement

/// Состояние лаунчера: приложения, папки, поиск. Папки сохраняются в JSON.
@MainActor
final class LauncherStore: ObservableObject {
    @Published private(set) var apps: [AppItem] = []
    @Published private(set) var folders: [Folder] = []
    @Published var search: String = "" {
        didSet { if !search.isEmpty { openFolderID = nil } }
    }
    @Published var openFolderID: UUID?
    /// Папка, только что созданная: в ней сразу фокусируем поле имени.
    @Published var freshFolderID: UUID?
    /// Меняется при каждом показе окна, чтобы вернуть фокус в поиск.
    @Published private(set) var showToken = UUID()

    var onHide: (() -> Void)?

    /// Прятать окно после запуска приложения (как Launchpad).
    @Published var hideAfterLaunch: Bool = UserDefaults.standard.object(forKey: "hideAfterLaunch") as? Bool ?? true {
        didSet { UserDefaults.standard.set(hideAfterLaunch, forKey: "hideAfterLaunch") }
    }
    /// Прятать окно при переключении на другое приложение.
    @Published var hideOnDeactivate: Bool = UserDefaults.standard.bool(forKey: "hideOnDeactivate") {
        didSet { UserDefaults.standard.set(hideOnDeactivate, forKey: "hideOnDeactivate") }
    }

    private var appsByID: [String: AppItem] = [:]

    private let saveURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CategoryMac", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("layout.json")
    }()

    init() {
        load()
        reload()
    }

    // MARK: - Данные

    func reload() {
        Task.detached(priority: .userInitiated) {
            let scanned = AppScanner.scan()
            await MainActor.run {
                self.apps = scanned
                self.appsByID = Dictionary(scanned.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            }
        }
    }

    func prepareForShow() {
        search = ""
        openFolderID = nil
        freshFolderID = nil
        showToken = UUID()
        reload()
    }

    var sortedFolders: [Folder] {
        folders.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Приложения, которые не лежат ни в одной папке.
    var unfiledApps: [AppItem] {
        let filed = Set(folders.flatMap(\.appIDs))
        return apps.filter { !filed.contains($0.id) }
    }

    func apps(in folder: Folder) -> [AppItem] {
        folder.appIDs.compactMap { appsByID[$0] }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var searchResults: [AppItem] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        let matches = apps.filter {
            $0.name.localizedCaseInsensitiveContains(q) ||
            ($0.category?.localizedCaseInsensitiveContains(q) ?? false) ||
            folderName(of: $0.id)?.localizedCaseInsensitiveContains(q) == true
        }
        // Сначала те, что начинаются с запроса.
        return matches.sorted { a, b in
            let ap = a.name.lowercased().hasPrefix(q.lowercased())
            let bp = b.name.lowercased().hasPrefix(q.lowercased())
            if ap != bp { return ap }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    func folder(id: UUID?) -> Folder? {
        guard let id else { return nil }
        return folders.first { $0.id == id }
    }

    func folderID(of appID: String) -> UUID? {
        folders.first { $0.appIDs.contains(appID) }?.id
    }

    func folderName(of appID: String) -> String? {
        folders.first { $0.appIDs.contains(appID) }?.name
    }

    // MARK: - Действия

    func launch(_ app: AppItem) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: app.url, configuration: config) { _, _ in }
        if hideAfterLaunch { onHide?() }
    }

    func launchFirstResult() {
        if let first = searchResults.first { launch(first) }
    }

    func revealInFinder(_ app: AppItem) {
        NSWorkspace.shared.activateFileViewerSelecting([app.url])
    }

    /// Переложить приложение в папку (из любой другой папки).
    func move(_ appID: String, to folderID: UUID) {
        detach(appID)
        guard let i = folders.firstIndex(where: { $0.id == folderID }) else { return }
        folders[i].appIDs.append(appID)
        dropEmptyFolders(except: folderID)
        save()
    }

    func removeFromFolder(_ appID: String) {
        guard folderID(of: appID) != nil else { return }
        detach(appID)
        dropEmptyFolders()
        save()
    }

    /// Перетащили одно приложение на другое — создаём папку, как в Launchpad.
    func combine(_ draggedID: String, onto targetID: String) {
        guard draggedID != targetID else { return }
        if let existing = folderID(of: targetID) {
            move(draggedID, to: existing)
            return
        }
        newFolder(with: [targetID, draggedID])
    }

    @discardableResult
    func newFolder(with appIDs: [String]) -> UUID {
        appIDs.forEach(detach)
        let suggested = appIDs.compactMap { appsByID[$0]?.category }.first ?? "Новая папка"
        let folder = Folder(name: uniqueName(suggested), appIDs: appIDs)
        folders.append(folder)
        dropEmptyFolders(except: folder.id)
        save()
        freshFolderID = folder.id
        openFolderID = folder.id
        return folder.id
    }

    func rename(_ folderID: UUID, to name: String) {
        guard let i = folders.firstIndex(where: { $0.id == folderID }) else { return }
        folders[i].name = name
        save()
    }

    func deleteFolder(_ folderID: UUID) {
        folders.removeAll { $0.id == folderID }
        if openFolderID == folderID { openFolderID = nil }
        save()
    }

    /// Разложить все приложения без папки по категориям App Store.
    func autoCategorize() {
        var byCategory: [String: [String]] = [:]
        for app in unfiledApps {
            if let cat = app.category { byCategory[cat, default: []].append(app.id) }
        }
        for (cat, ids) in byCategory {
            if let i = folders.firstIndex(where: { $0.name == cat }) {
                folders[i].appIDs.append(contentsOf: ids)
            } else if ids.count >= 2 {
                folders.append(Folder(name: cat, appIDs: ids))
            }
        }
        save()
    }

    func resetAllFolders() {
        folders = []
        openFolderID = nil
        save()
    }

    /// Esc: закрыть папку → очистить поиск → спрятать окно.
    func handleEscape() {
        if openFolderID != nil {
            openFolderID = nil
        } else if !search.isEmpty {
            search = ""
        } else {
            onHide?()
        }
    }

    // MARK: - Автозапуск

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do {
                if newValue { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("CategoryMac: login item error: \(error)")
            }
        }
    }

    // MARK: - Внутреннее

    private func detach(_ appID: String) {
        for i in folders.indices {
            folders[i].appIDs.removeAll { $0 == appID }
        }
    }

    private func dropEmptyFolders(except keep: UUID? = nil) {
        folders.removeAll { $0.appIDs.isEmpty && $0.id != keep }
        if let open = openFolderID, folder(id: open) == nil { openFolderID = nil }
    }

    private func uniqueName(_ base: String) -> String {
        let names = Set(folders.map(\.name))
        if !names.contains(base) { return base }
        var n = 2
        while names.contains("\(base) \(n)") { n += 1 }
        return "\(base) \(n)"
    }

    private func load() {
        guard let data = try? Data(contentsOf: saveURL),
              let layout = try? JSONDecoder().decode(Layout.self, from: data) else { return }
        folders = layout.folders
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(Layout(folders: folders)) else { return }
        try? data.write(to: saveURL, options: .atomic)
    }
}

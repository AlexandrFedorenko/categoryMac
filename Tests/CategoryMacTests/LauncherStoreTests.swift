import XCTest
@testable import CategoryMac

@MainActor
final class LauncherStoreTests: XCTestCase {
    private var directory: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!

    private let xcode = AppItem(id: "com.apple.dt.Xcode", name: "Xcode", url: URL(filePath: "/Applications/Xcode.app"), category: "Developer Tools")
    private let terminal = AppItem(id: "com.apple.Terminal", name: "Terminal", url: URL(filePath: "/System/Applications/Utilities/Terminal.app"), category: "Utilities")
    private let safari = AppItem(id: "com.apple.Safari", name: "Safari", url: URL(filePath: "/Applications/Safari.app"), category: nil)
    private let vsCode = AppItem(id: "com.microsoft.VSCode", name: "Visual Studio Code", url: URL(filePath: "/Applications/Visual Studio Code.app"), category: "Developer Tools")

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        suiteName = "CategoryMacTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
        defaults.removePersistentDomain(forName: suiteName)
    }

    private var storage: LayoutStorage {
        LayoutStorage(fileURL: directory.appending(path: "layout.json"))
    }

    private func makeStore(apps: [AppItem]? = nil) async -> LauncherStore {
        let installed = apps ?? [safari, terminal, vsCode, xcode]
        let store = LauncherStore(storage: storage, defaults: defaults, scanner: { installed })
        await store.refresh()
        return store
    }

    // MARK: - Folders

    func testCombiningTwoAppsCreatesNamedFolderAndOpensIt() async {
        let store = await makeStore()

        store.combine(vsCode.id, onto: xcode.id)

        XCTAssertEqual(store.folders.count, 1)
        let folder = store.folders[0]
        XCTAssertEqual(folder.name, "Developer Tools")
        XCTAssertEqual(Set(folder.appIDs), [xcode.id, vsCode.id])
        XCTAssertEqual(store.openFolderID, folder.id)
        XCTAssertEqual(store.folderPendingRename, folder.id)
        XCTAssertEqual(store.unfiledApps.map(\.id), [safari.id, terminal.id])
    }

    func testCombiningOntoAppInFolderAddsToThatFolder() async {
        let store = await makeStore()
        store.combine(vsCode.id, onto: xcode.id)

        store.combine(safari.id, onto: xcode.id)

        XCTAssertEqual(store.folders.count, 1)
        XCTAssertEqual(store.folders[0].appIDs.count, 3)
    }

    func testMovingLastAppOutDeletesSourceFolder() async {
        let store = await makeStore()
        let first = store.createFolder(with: [safari.id])
        let second = store.createFolder(with: [terminal.id])

        store.move(safari.id, to: second)

        XCTAssertNil(store.folder(id: first))
        XCTAssertEqual(Set(store.folder(id: second)?.appIDs ?? []), [safari.id, terminal.id])
    }

    func testEmptyFolderSurvivesUnrelatedChanges() async {
        let store = await makeStore()
        let empty = store.createFolder()

        store.combine(vsCode.id, onto: xcode.id)
        store.removeFromFolder(vsCode.id)

        XCTAssertNotNil(store.folder(id: empty))
    }

    func testRemovingLastAppDeletesFolder() async {
        let store = await makeStore()
        store.createFolder(with: [safari.id])

        store.removeFromFolder(safari.id)

        XCTAssertTrue(store.folders.isEmpty)
    }

    func testUnknownIdentifiersAreIgnored() async {
        let store = await makeStore()

        // E.g. plain text dragged in from another app.
        store.combine("some dragged text", onto: xcode.id)
        let folder = store.createFolder(with: ["not.installed", safari.id])

        XCTAssertEqual(store.folders.count, 1)
        XCTAssertEqual(store.folder(id: folder)?.appIDs, [safari.id])
    }

    func testDuplicateFolderNamesGetNumbered() async {
        let store = await makeStore()
        store.createFolder()
        store.createFolder()

        XCTAssertEqual(store.sortedFolders.map(\.name), ["New Folder", "New Folder 2"])
    }

    func testDeletingFolderReturnsAppsToGrid() async {
        let store = await makeStore()
        let folder = store.createFolder(with: [safari.id, terminal.id])

        store.deleteFolder(folder)

        XCTAssertTrue(store.folders.isEmpty)
        XCTAssertEqual(store.unfiledApps.count, 4)
        XCTAssertNil(store.openFolderID)
    }

    func testAutoCategorizeGroupsByCategory() async {
        let store = await makeStore()

        store.autoCategorize()

        // Two developer tools form a folder; a single utility does not; Safari has no category.
        XCTAssertEqual(store.folders.map(\.name), ["Developer Tools"])
        XCTAssertEqual(Set(store.unfiledApps.map(\.id)), [safari.id, terminal.id])
    }

    func testAutoCategorizeFillsExistingFolderWithSameName() async {
        let store = await makeStore()
        let utilities = store.createFolder(with: [safari.id])
        store.rename(utilities, to: "Utilities")

        store.autoCategorize()

        XCTAssertEqual(Set(store.folder(id: utilities)?.appIDs ?? []), [safari.id, terminal.id])
    }

    // MARK: - Persistence

    func testFoldersPersistAcrossLaunches() async {
        let store = await makeStore()
        let folder = store.createFolder(with: [safari.id])
        store.rename(folder, to: "Интернет")

        let relaunched = await makeStore()

        XCTAssertEqual(relaunched.folders.map(\.name), ["Интернет"])
        XCTAssertEqual(relaunched.folders.first?.appIDs, [safari.id])
    }

    func testUninstalledAppsStayInLayoutButAreHidden() async {
        let store = await makeStore()
        store.createFolder(with: [safari.id, xcode.id])

        let relaunched = await makeStore(apps: [safari, terminal])

        XCTAssertEqual(relaunched.folders.first?.appIDs.count, 2)
        XCTAssertEqual(relaunched.apps(in: relaunched.folders[0]).map(\.id), [safari.id])
    }

    func testPreferencesPersist() async {
        let store = await makeStore()
        XCTAssertTrue(store.hideAfterLaunch)
        XCTAssertFalse(store.hideOnDeactivate)

        store.hideAfterLaunch = false
        store.hideOnDeactivate = true

        let relaunched = await makeStore()
        XCTAssertFalse(relaunched.hideAfterLaunch)
        XCTAssertTrue(relaunched.hideOnDeactivate)
    }

    // MARK: - Search and Escape

    func testSearchRanksPrefixMatchesFirstAndMatchesFolderNames() async {
        let store = await makeStore()
        let folder = store.createFolder(with: [safari.id])
        store.rename(folder, to: "Браузеры")

        store.search = "code"
        XCTAssertEqual(store.searchResults.map(\.id), [vsCode.id, xcode.id]) // no prefix match: by name

        store.search = "x"
        XCTAssertEqual(store.searchResults.first?.id, xcode.id)

        store.search = "браузер"
        XCTAssertEqual(store.searchResults.map(\.id), [safari.id])
    }

    func testTypingInSearchClosesOpenFolder() async {
        let store = await makeStore()
        store.createFolder(with: [safari.id])

        store.search = "s"

        XCTAssertNil(store.openFolderID)
    }

    func testEscapeClosesFolderThenClearsSearchThenHides() async {
        let store = await makeStore()
        var hideRequests = 0
        store.onRequestHide = { hideRequests += 1 }
        store.createFolder(with: [safari.id])

        store.handleEscape()
        XCTAssertNil(store.openFolderID)

        store.search = "x"
        store.handleEscape()
        XCTAssertEqual(store.search, "")
        XCTAssertEqual(hideRequests, 0)

        store.handleEscape()
        XCTAssertEqual(hideRequests, 1)
    }
}

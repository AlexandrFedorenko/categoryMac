import XCTest
@testable import CategoryMac

@MainActor
final class OrderingAndNavigationTests: XCTestCase {
    private var directory: URL!
    private var suiteName: String!
    private var launched: [String] = []

    private let apps = ["Alpha", "Bravo", "Charlie", "Delta", "Echo"].map {
        AppItem(id: "test.\($0.lowercased())", name: $0, url: URL(filePath: "/Applications/\($0).app"), category: nil)
    }

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        suiteName = "CategoryMacTests.\(UUID().uuidString)"
        launched = []
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
        UserDefaults().removePersistentDomain(forName: suiteName)
    }

    private func makeStore() async -> LauncherStore {
        let installed = apps
        let store = LauncherStore(
            storage: LayoutStorage(fileURL: directory.appending(path: "layout.json")),
            settings: AppSettings(defaults: UserDefaults(suiteName: suiteName)!),
            scanner: { installed }
        )
        store.openApplication = { [weak self] app in self?.launched.append(app.id) }
        await store.refresh()
        return store
    }

    private func names(_ store: LauncherStore) -> [String] {
        store.topLevelEntries.map { entry in
            switch entry {
            case .app(let app): app.name
            case .folder(let folder): "[\(folder.name)]"
            }
        }
    }

    private func id(_ name: String) -> String { "test.\(name.lowercased())" }

    // MARK: - Ordering

    func testDefaultOrderIsFoldersThenAppsByName() async {
        let store = await makeStore()
        let folder = store.createFolder(with: [id("Delta")])
        store.rename(folder, to: "Zeta")

        XCTAssertEqual(names(store), ["[Zeta]", "Alpha", "Bravo", "Charlie", "Echo"])
    }

    func testPlacingAnAppBeforeAndAfterAnother() async {
        let store = await makeStore()

        store.drop(.app(id("Echo")), onto: .app(id("Alpha")), zone: .before, in: .topLevel)
        XCTAssertEqual(names(store), ["Echo", "Alpha", "Bravo", "Charlie", "Delta"])

        store.drop(.app(id("Echo")), onto: .app(id("Charlie")), zone: .after, in: .topLevel)
        XCTAssertEqual(names(store), ["Alpha", "Bravo", "Charlie", "Echo", "Delta"])
    }

    func testCustomOrderPersists() async {
        let store = await makeStore()
        store.drop(.app(id("Delta")), onto: .app(id("Alpha")), zone: .before, in: .topLevel)

        let relaunched = await makeStore()

        XCTAssertEqual(names(relaunched), ["Delta", "Alpha", "Bravo", "Charlie", "Echo"])
    }

    func testCombiningCreatesFolderInTargetsPlace() async {
        let store = await makeStore()
        store.drop(.app(id("Echo")), onto: .app(id("Alpha")), zone: .before, in: .topLevel)

        store.drop(.app(id("Charlie")), onto: .app(id("Bravo")), zone: .into, in: .topLevel)

        let folderName = store.folders[0].name
        XCTAssertEqual(names(store), ["Echo", "Alpha", "[\(folderName)]", "Delta"])
    }

    func testDroppingIntoFolderAddsApp() async {
        let store = await makeStore()
        let folder = store.createFolder(with: [id("Alpha")])

        store.drop(.app(id("Bravo")), onto: .folder(folder), zone: .into, in: .topLevel)

        XCTAssertEqual(store.folder(id: folder)?.appIDs, [id("Alpha"), id("Bravo")])
    }

    func testFoldersCanBeReorderedButNotNested() async {
        let store = await makeStore()
        let folder = store.createFolder(with: [id("Alpha")])

        XCTAssertFalse(store.canDrop(.folder(folder), into: .app(id("Echo")), in: .topLevel))
        XCTAssertTrue(store.canDrop(.app(id("Echo")), into: .folder(folder), in: .topLevel))

        store.drop(.folder(folder), onto: .app(id("Echo")), zone: .after, in: .topLevel)
        XCTAssertEqual(names(store).last, "[\(store.folders[0].name)]")
    }

    func testDraggingAppOutOfFolderToAPosition() async {
        let store = await makeStore()
        store.createFolder(with: [id("Alpha"), id("Bravo")])

        store.drop(.app(id("Alpha")), onto: .app(id("Echo")), zone: .after, in: .topLevel)

        XCTAssertEqual(store.folders[0].appIDs, [id("Bravo")])
        XCTAssertEqual(names(store).last, "Alpha")
    }

    func testReorderingInsideFolder() async {
        let store = await makeStore()
        let folder = store.createFolder(with: [id("Alpha"), id("Bravo"), id("Charlie")])

        store.drop(.app(id("Charlie")), onto: .app(id("Alpha")), zone: .before, in: .folder(folder))
        XCTAssertEqual(store.folder(id: folder)?.appIDs, [id("Charlie"), id("Alpha"), id("Bravo")])

        store.drop(.app(id("Charlie")), onto: .app(id("Bravo")), zone: .after, in: .folder(folder))
        XCTAssertEqual(store.folder(id: folder)?.appIDs, [id("Alpha"), id("Bravo"), id("Charlie")])
    }

    func testDroppingOnBackgroundTakesAppOutOfFolder() async {
        let store = await makeStore()
        store.createFolder(with: [id("Alpha"), id("Bravo")])

        store.dropOnBackground(.app(id("Alpha")))

        XCTAssertEqual(store.folders[0].appIDs, [id("Bravo")])
    }

    func testSortAlphabeticallyResetsCustomOrder() async {
        let store = await makeStore()
        let folder = store.createFolder(with: [id("Charlie"), id("Alpha")])
        store.drop(.app(id("Echo")), onto: .app(id("Bravo")), zone: .before, in: .topLevel)

        store.sortAlphabetically()

        XCTAssertTrue(store.layout.order.isEmpty)
        XCTAssertEqual(store.folder(id: folder)?.appIDs, [id("Alpha"), id("Charlie")])
        XCTAssertEqual(Array(names(store).dropFirst()), ["Bravo", "Delta", "Echo"])
    }

    func testLayoutFromOlderVersionWithoutOrderStillLoads() throws {
        let json = #"{"folders":[{"id":"6F1A2B3C-0000-4000-8000-000000000001","name":"Dev","appIDs":["a"]}]}"#
        let layout = try JSONDecoder().decode(Layout.self, from: Data(json.utf8))
        XCTAssertEqual(layout.folders.map(\.name), ["Dev"])
        XCTAssertTrue(layout.order.isEmpty)
    }

    func testUnknownOrderEntriesAreSkipped() throws {
        let json = #"{"folders":[],"order":["app:test.alpha","something-else","folder:not-a-uuid"]}"#
        let layout = try JSONDecoder().decode(Layout.self, from: Data(json.utf8))
        XCTAssertEqual(layout.order, [.app("test.alpha")])
    }

    // MARK: - Keyboard navigation

    func testArrowKeysMoveThroughGrid() async {
        let store = await makeStore()
        store.gridColumns = 2 // Alpha Bravo / Charlie Delta / Echo

        store.moveSelection(.right)
        XCTAssertEqual(store.selection, .app(id("Alpha")), "First arrow press selects the first item")

        store.moveSelection(.right)
        XCTAssertEqual(store.selection, .app(id("Bravo")))
        store.moveSelection(.down)
        XCTAssertEqual(store.selection, .app(id("Delta")))
        store.moveSelection(.down)
        XCTAssertEqual(store.selection, .app(id("Echo")), "Down into a shorter last row picks its last item")
        store.moveSelection(.down)
        XCTAssertEqual(store.selection, .app(id("Echo")), "Stops at the edge")
        store.moveSelection(.up)
        XCTAssertEqual(store.selection, .app(id("Charlie")))
        store.moveSelection(.left)
        XCTAssertEqual(store.selection, .app(id("Bravo")))
    }

    func testReturnLaunchesSelectedApp() async {
        let store = await makeStore()
        store.selection = .app(id("Charlie"))

        store.activateSelection()

        XCTAssertEqual(launched, [id("Charlie")])
    }

    func testReturnOpensSelectedFolderAndSelectsItsFirstApp() async {
        let store = await makeStore()
        let folder = store.createFolder(with: [id("Bravo"), id("Alpha")])
        store.closeFolder()
        store.selection = .folder(folder)

        store.activateSelection()

        XCTAssertEqual(store.openFolderID, folder)
        XCTAssertEqual(store.selection, .app(id("Bravo")))
        XCTAssertEqual(store.navigableItems, [.app(id("Bravo")), .app(id("Alpha"))])
    }

    func testEscapeReturnsSelectionToClosedFolder() async {
        let store = await makeStore()
        let folder = store.createFolder(with: [id("Alpha")])

        store.handleEscape()

        XCTAssertNil(store.openFolderID)
        XCTAssertEqual(store.selection, .folder(folder))
    }

    func testSearchSelectsBestMatchSoReturnOpensIt() async {
        let store = await makeStore()

        store.search = "ch"
        XCTAssertEqual(store.selection, .app(id("Charlie")))

        store.activateSelection()
        XCTAssertEqual(launched, [id("Charlie")])
    }
}

@MainActor
final class AppSettingsTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "CategoryMacTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testDefaults() {
        let settings = AppSettings(defaults: defaults)
        XCTAssertTrue(settings.hideAfterLaunch)
        XCTAssertFalse(settings.hideOnDeactivate)
        XCTAssertEqual(settings.shortcut, .default)
    }

    func testPreferencesPersist() {
        let settings = AppSettings(defaults: defaults)
        settings.hideAfterLaunch = false
        settings.hideOnDeactivate = true
        settings.shortcut = Shortcut(keyCode: 40, modifiers: 256 | 4096, character: "K")

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertFalse(reloaded.hideAfterLaunch)
        XCTAssertTrue(reloaded.hideOnDeactivate)
        XCTAssertEqual(reloaded.shortcut, Shortcut(keyCode: 40, modifiers: 256 | 4096, character: "K"))
    }

    func testClearedShortcutStaysOff() {
        let settings = AppSettings(defaults: defaults)
        settings.shortcut = nil

        XCTAssertNil(AppSettings(defaults: defaults).shortcut)
    }
}

final class ShortcutTests: XCTestCase {
    func testDisplayString() {
        XCTAssertEqual(Shortcut.default.displayString, "⌥Space")
        // controlKey = 4096, cmdKey = 256, shiftKey = 512
        XCTAssertEqual(Shortcut(keyCode: 40, modifiers: 4096 | 256, character: "K").displayString, "⌃⌘K")
        XCTAssertEqual(Shortcut(keyCode: 122, modifiers: 512, character: "").displayString, "⇧F1")
        XCTAssertEqual(Shortcut(keyCode: 126, modifiers: 2048, character: "").displayString, "⌥↑")
    }
}

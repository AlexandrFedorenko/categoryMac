import XCTest
@testable import CategoryMac

@MainActor
final class TrashTests: XCTestCase {
    private var directory: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!

    private let xcode = AppItem(id: "com.apple.dt.Xcode", name: "Xcode", url: URL(filePath: "/Applications/Xcode.app"), category: "Developer Tools")
    private let terminal = AppItem(id: "com.apple.Terminal", name: "Terminal", url: URL(filePath: "/System/Applications/Utilities/Terminal.app"), category: "Utilities")
    private let safari = AppItem(id: "com.apple.Safari", name: "Safari", url: URL(filePath: "/Applications/Safari.app"), category: nil)

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        suiteName = "CategoryMacTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
        defaults.removePersistentDomain(forName: suiteName)
    }

    /// A store whose "disk" loses an app when it is trashed.
    private func makeStore(failWith error: Error? = nil) async -> (LauncherStore, () -> [String]) {
        final class Disk: @unchecked Sendable { var apps: [AppItem] = []; var trashed: [String] = [] }
        let disk = Disk()
        disk.apps = [safari, terminal, xcode]
        let store = LauncherStore(
            storage: LayoutStorage(fileURL: directory.appending(path: "layout.json")),
            settings: AppSettings(defaults: defaults),
            scanner: { disk.apps }
        )
        store.canTrashApplication = { !$0.url.path.hasPrefix("/System/") }
        store.trashApplication = { app in
            if let error { throw error }
            disk.trashed.append(app.id)
            disk.apps.removeAll { $0.id == app.id }
        }
        await store.refresh()
        return (store, { disk.trashed })
    }

    func testTrashAsksForConfirmationFirst() async {
        let (store, trashed) = await makeStore()

        store.requestTrash(xcode)

        XCTAssertEqual(store.appPendingTrash?.id, xcode.id)
        XCTAssertEqual(trashed(), [])
    }

    func testConfirmingTrashRemovesAppButKeepsItsFolderSlot() async {
        let (store, trashed) = await makeStore()
        let folder = store.createFolder(with: [xcode.id, safari.id])
        store.selection = .app(xcode.id)

        store.requestTrash(xcode)
        await store.confirmTrash()

        XCTAssertEqual(trashed(), [xcode.id])
        XCTAssertNil(store.appPendingTrash)
        XCTAssertNil(store.selection)
        XCTAssertFalse(store.apps.contains { $0.id == xcode.id })
        // Kept in the layout: put back from the Trash, it returns to the same folder.
        XCTAssertEqual(store.folder(id: folder)?.appIDs, [xcode.id, safari.id])
    }

    func testSystemAppsCannotBeTrashed() async {
        let (store, _) = await makeStore()

        store.requestTrash(terminal)

        XCTAssertNil(store.appPendingTrash)
        XCTAssertFalse(store.canTrash(terminal))
    }

    func testFailureIsReported() async {
        let (store, _) = await makeStore(failWith: AppTrash.Failure.running("Xcode"))

        store.requestTrash(xcode)
        await store.confirmTrash()

        XCTAssertNotNil(store.trashError)
        XCTAssertTrue(store.apps.contains { $0.id == xcode.id })
    }

    func testCancelledPasswordPromptIsSilent() async {
        let (store, _) = await makeStore(failWith: CancellationError())

        store.requestTrash(xcode)
        await store.confirmTrash()

        XCTAssertNil(store.trashError)
    }

    func testCommandDeleteTrashesSelectedApp() async {
        let (store, _) = await makeStore()
        store.selection = .app(safari.id)

        store.requestTrashForSelection()

        XCTAssertEqual(store.appPendingTrash?.id, safari.id)
    }

    func testAppleScriptStringEscapesQuotes() {
        XCTAssertEqual(AppTrash.appleScriptString(#"/Applications/A "B"\C.app"#), #""/Applications/A \"B\"\\C.app""#)
    }

    func testRealAppTrashRules() {
        XCTAssertFalse(AppTrash.canTrash(terminal))
        XCTAssertTrue(AppTrash.canTrash(xcode))
    }
}

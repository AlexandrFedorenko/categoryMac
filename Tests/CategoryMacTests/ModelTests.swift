import XCTest
@testable import CategoryMac

final class AppCategoryTests: XCTestCase {
    func testKnownCategories() {
        XCTAssertEqual(name("public.app-category.developer-tools"), "Developer Tools")
        XCTAssertEqual(name("public.app-category.graphics-design"), "Graphics & Design")
        XCTAssertEqual(name("public.app-category.travel"), "Travel")
    }

    func testAllGameGenresBecomeGames() {
        XCTAssertEqual(name("public.app-category.games"), "Games")
        XCTAssertEqual(name("public.app-category.puzzle-games"), "Games")
        XCTAssertEqual(name("public.app-category.action-games"), "Games")
    }

    func testUnknownCategoryFallsBackToUtilitiesFolderPath() {
        XCTAssertNil(name("public.app-category.something-new"))
        XCTAssertNil(name(nil))
        XCTAssertEqual(
            AppCategory.folderName(forCategoryType: nil, path: "/System/Applications/Utilities/Terminal.app"),
            "Utilities"
        )
    }

    private func name(_ type: String?) -> String? {
        AppCategory.folderName(forCategoryType: type, path: "/Applications/App.app")
    }
}

final class AppScannerTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        // /var is a symlink to /private/var; use the canonical path, as the scanner reports it.
        let canonical = try temporary.resourceValues(forKeys: [.canonicalPathKey]).canonicalPath
        root = URL(filePath: canonical ?? temporary.path, directoryHint: .isDirectory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testFindsAppsInNestedFoldersAndReadsInfoPlist() throws {
        try makeApp("Alpha", in: root, info: [
            "CFBundleIdentifier": "test.alpha",
            "LSApplicationCategoryType": "public.app-category.music",
        ])
        try makeApp("Beta", in: root.appending(path: "Vendor Suite"), info: ["CFBundleIdentifier": "test.beta"])

        let apps = AppScanner.scan(roots: [root])

        XCTAssertEqual(apps.map(\.id), ["test.alpha", "test.beta"])
        XCTAssertEqual(apps.map(\.name), ["Alpha", "Beta"])
        XCTAssertEqual(apps.first?.category, "Music")
    }

    func testSkipsBackgroundOnlyApps() throws {
        try makeApp("Agent", in: root, info: ["CFBundleIdentifier": "test.agent", "LSBackgroundOnly": true])

        XCTAssertTrue(AppScanner.scan(roots: [root]).isEmpty)
    }

    func testFallsBackToPathWhenBundleHasNoIdentifier() throws {
        let url = try makeApp("Plain", in: root, info: [:])

        XCTAssertEqual(AppScanner.scan(roots: [root]).first?.id, url.path)
    }

    func testFirstRootWinsForDuplicateIdentifiers() throws {
        let first = root.appending(path: "first")
        let second = root.appending(path: "second")
        try makeApp("Copy", in: first, info: ["CFBundleIdentifier": "test.dup"])
        try makeApp("Copy", in: second, info: ["CFBundleIdentifier": "test.dup"])

        let apps = AppScanner.scan(roots: [first, second])

        XCTAssertEqual(apps.count, 1)
        XCTAssertTrue(apps[0].url.path.hasPrefix(first.path))
    }

    func testMissingRootIsIgnored() {
        XCTAssertTrue(AppScanner.scan(roots: [root.appending(path: "missing")]).isEmpty)
    }

    @discardableResult
    private func makeApp(_ name: String, in directory: URL, info: [String: Any]) throws -> URL {
        let app = directory.appending(path: "\(name).app")
        let contents = app.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: contents.appending(path: "Info.plist"))
        return app
    }
}

final class LayoutStorageTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testMissingFileLoadsEmptyLayout() {
        let storage = LayoutStorage(fileURL: directory.appending(path: "layout.json"))
        XCTAssertEqual(storage.load(), Layout())
    }

    func testRoundTrip() throws {
        let storage = LayoutStorage(fileURL: directory.appending(path: "layout.json"))
        let layout = Layout(folders: [Folder(name: "Games", appIDs: ["a", "b"])])

        try storage.save(layout)

        XCTAssertEqual(storage.load(), layout)
    }

    func testUnreadableFileIsMovedAsideNotLost() throws {
        let storage = LayoutStorage(fileURL: directory.appending(path: "layout.json"))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: storage.fileURL)

        XCTAssertEqual(storage.load(), Layout())

        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertFalse(files.contains("layout.json"))
        XCTAssertEqual(files.filter { $0.hasPrefix("layout.unreadable-") }.count, 1)
    }
}

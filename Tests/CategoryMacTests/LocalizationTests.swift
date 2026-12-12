import XCTest

/// Guards against a string being added to the interface but not translated.
final class LocalizationTests: XCTestCase {
    private static let localizationDirectory = URL(filePath: #filePath)
        .deletingLastPathComponent() // CategoryMacTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // package root
        .appending(path: "Resources/Localization")

    private func strings(_ language: String) throws -> [String: String] {
        let url = Self.localizationDirectory.appending(path: "\(language).lproj/Localizable.strings")
        let table = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String], "Cannot read \(url.path)")
        XCTAssertFalse(table.isEmpty)
        return table
    }

    func testEveryLanguageHasTheSameKeys() throws {
        let base = Set(try strings("en").keys)
        for language in ["ru", "uk"] {
            let keys = Set(try strings(language).keys)
            XCTAssertEqual(keys.subtracting(base), [], "\(language): keys missing from en")
            XCTAssertEqual(base.subtracting(keys), [], "\(language): untranslated keys")
        }
    }

    func testTranslationsKeepFormatSpecifiers() throws {
        let base = try strings("en")
        for language in ["ru", "uk"] {
            for (key, value) in try strings(language) {
                XCTAssertEqual(
                    key.components(separatedBy: "%@").count,
                    value.components(separatedBy: "%@").count,
                    "\(language): \"\(key)\" changes its %@ placeholders"
                )
                XCTAssertFalse(value.isEmpty, "\(language): \"\(key)\" is empty")
            }
            XCTAssertNotNil(base["Folder %@"])
        }
    }
}

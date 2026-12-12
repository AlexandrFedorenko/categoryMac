import Foundation

/// Reads and writes the user's `Layout` as a JSON file.
struct LayoutStorage: Sendable {
    let fileURL: URL

    /// `~/Library/Application Support/CategoryMac/layout.json`
    static var `default`: LayoutStorage {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return LayoutStorage(fileURL: support.appending(path: "CategoryMac/layout.json"))
    }

    /// Loads the saved layout. A missing file yields an empty layout. A file that cannot be
    /// decoded is moved aside (not overwritten), so the user's folders can still be recovered.
    func load() -> Layout {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return Layout() }
        do {
            let data = try Data(contentsOf: fileURL)
            return try JSONDecoder().decode(Layout.self, from: data)
        } catch {
            Log.storage.error("Cannot read layout: \(error.localizedDescription, privacy: .public)")
            backUpUnreadableFile()
            return Layout()
        }
    }

    func save(_ layout: Layout) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(layout)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: fileURL, options: .atomic)
    }

    /// URL the unreadable file is moved to, e.g. `layout.unreadable-1765550000.json`.
    func backupURL(at date: Date = .now) -> URL {
        let stamp = Int(date.timeIntervalSince1970)
        return fileURL.deletingPathExtension()
            .appendingPathExtension("unreadable-\(stamp)")
            .appendingPathExtension("json")
    }

    private func backUpUnreadableFile() {
        let backup = backupURL()
        do {
            try FileManager.default.moveItem(at: fileURL, to: backup)
            Log.storage.notice("Unreadable layout moved to \(backup.path, privacy: .public)")
        } catch {
            Log.storage.error("Cannot back up layout: \(error.localizedDescription, privacy: .public)")
        }
    }
}

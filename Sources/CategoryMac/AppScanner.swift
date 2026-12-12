import Foundation

/// Ищет установленные приложения в стандартных папках.
enum AppScanner {
    static var searchRoots: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: "/System/Applications"),
            home.appendingPathComponent("Applications"),
        ]
    }

    static func scan() -> [AppItem] {
        var result: [String: AppItem] = [:]
        for root in searchRoots {
            collect(in: root, depth: 0, into: &result)
        }
        return result.values.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private static func collect(in dir: URL, depth: Int, into result: inout [String: AppItem]) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        for url in items {
            if url.pathExtension == "app" {
                if let app = makeItem(url), result[app.id] == nil {
                    result[app.id] = app
                }
            } else if depth < 2,
                      (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                // Подпапки вроде /Applications/Utilities или /Applications/Adobe Photoshop
                collect(in: url, depth: depth + 1, into: &result)
            }
        }
    }

    private static func makeItem(_ url: URL) -> AppItem? {
        let resolved = url.resolvingSymlinksInPath()
        let bundle = Bundle(url: resolved)
        let info = bundle?.infoDictionary
        // Пропускаем фоновые агенты без интерфейса.
        if (info?["LSBackgroundOnly"] as? Bool) == true { return nil }

        var name = FileManager.default.displayName(atPath: url.path)
        if name.hasSuffix(".app") { name = String(name.dropLast(4)) }

        let id = bundle?.bundleIdentifier ?? url.path
        let category = Categories.name(
            for: info?["LSApplicationCategoryType"] as? String,
            path: url.path
        )
        return AppItem(id: id, name: name, url: url, category: category)
    }
}

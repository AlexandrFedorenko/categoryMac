import Foundation

/// Finds installed applications in the standard application folders.
enum AppScanner {
    /// Folders searched by default.
    static var defaultRoots: [URL] {
        [
            URL(filePath: "/Applications"),
            URL(filePath: "/System/Applications"),
            FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications"),
        ]
    }

    /// How deep to descend into plain (non-bundle) subfolders, e.g. `/Applications/Utilities`.
    private static let maxDepth = 2

    /// Scans `roots` and returns apps sorted by name. When two bundles share an identifier,
    /// the first one found wins (roots are searched in order).
    static func scan(roots: [URL] = defaultRoots) -> [AppItem] {
        var found: [String: AppItem] = [:]
        for root in roots {
            collect(in: root, depth: 0, into: &found)
        }
        return found.values.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private static func collect(in directory: URL, depth: Int, into found: inout [String: AppItem]) {
        let entries: [URL]
        do {
            entries = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
        } catch {
            return // A missing root such as ~/Applications is normal.
        }

        for url in entries {
            if url.pathExtension == "app" {
                if let app = makeItem(at: url), found[app.id] == nil {
                    found[app.id] = app
                }
            } else if depth < maxDepth,
                      (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                collect(in: url, depth: depth + 1, into: &found)
            }
        }
    }

    /// Builds an `AppItem` from a bundle, or returns `nil` for faceless background apps.
    static func makeItem(at url: URL) -> AppItem? {
        let info = infoDictionary(of: url)
        if info?["LSBackgroundOnly"] as? Bool == true { return nil }

        var name = FileManager.default.displayName(atPath: url.path)
        if name.hasSuffix(".app") { name.removeLast(4) }

        let bundleID = info?["CFBundleIdentifier"] as? String
        let category = AppCategory.folderName(
            forCategoryType: info?["LSApplicationCategoryType"] as? String,
            path: url.path
        )
        return AppItem(id: bundleID ?? url.path, name: name, url: url, category: category)
    }

    /// Reads Info.plist directly instead of using `Bundle(url:)`, which caches bundles
    /// for the lifetime of the process and would return stale data after app updates.
    private static func infoDictionary(of url: URL) -> [String: Any]? {
        let bundle = url.resolvingSymlinksInPath()
        let candidates = [
            bundle.appending(path: "Contents/Info.plist"),
            // iPhone/iPad apps installed on Apple silicon Macs.
            bundle.appending(path: "WrappedBundle/Info.plist"),
        ]
        for plist in candidates {
            if let dict = NSDictionary(contentsOf: plist) as? [String: Any] { return dict }
        }
        return nil
    }
}

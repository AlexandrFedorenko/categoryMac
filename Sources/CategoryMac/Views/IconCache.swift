import AppKit

/// Caches app icons so the grid doesn't ask Launch Services for them on every redraw.
@MainActor
final class IconCache {
    static let shared = IconCache()

    private let cache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 1_000
        return cache
    }()

    func icon(for url: URL) -> NSImage {
        if let cached = cache.object(forKey: url as NSURL) { return cached }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 128, height: 128)
        cache.setObject(icon, forKey: url as NSURL)
        return icon
    }
}

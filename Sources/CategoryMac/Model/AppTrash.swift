import AppKit

/// Moves application bundles to the Trash, the way Finder does.
enum AppTrash {
    enum Failure: LocalizedError {
        /// The app is open; Finder refuses to trash a running app too.
        case running(String)
        /// Part of macOS (or this app itself), which can't be removed.
        case protected(String)
        case failed(String, String)

        var errorDescription: String? {
            switch self {
            case .running(let name):
                String(localized: "“\(name)” is open. Quit it, then try again.")
            case .protected(let name):
                String(localized: "“\(name)” is part of macOS and can’t be moved to the Trash.")
            case .failed(let name, let reason):
                String(localized: "Cannot move “\(name)” to the Trash: \(reason)")
            }
        }
    }

    /// Whether the app may be offered for deletion at all.
    static func canTrash(_ app: AppItem) -> Bool {
        let path = app.url.resolvingSymlinksInPath().path
        if path.hasPrefix("/System/") { return false }
        return path != Bundle.main.bundleURL.resolvingSymlinksInPath().path
    }

    /// Moves the app to the Trash. Apps the user can't write to (such as App Store apps,
    /// owned by root) are handed to Finder, which asks for an administrator password.
    @MainActor
    static func trash(_ app: AppItem) async throws {
        guard canTrash(app) else { throw Failure.protected(app.name) }
        if isRunning(app) { throw Failure.running(app.name) }

        do {
            try await recycle(app.url)
        } catch let error as NSError where isPermissionError(error) {
            try await trashWithFinder(app)
        } catch {
            throw Failure.failed(app.name, error.localizedDescription)
        }
    }

    private static func isRunning(_ app: AppItem) -> Bool {
        let path = app.url.resolvingSymlinksInPath().path
        return NSWorkspace.shared.runningApplications.contains {
            $0.bundleURL?.resolvingSymlinksInPath().path == path
        }
    }

    private static func recycle(_ url: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            NSWorkspace.shared.recycle([url]) { _, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    private static func isPermissionError(_ error: NSError) -> Bool {
        let codes = [NSFileWriteNoPermissionError, NSFileReadNoPermissionError]
        if error.domain == NSCocoaErrorDomain, codes.contains(error.code) { return true }
        if error.domain == NSPOSIXErrorDomain, [Int(EACCES), Int(EPERM)].contains(error.code) { return true }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError { return isPermissionError(underlying) }
        return false
    }

    /// Asks Finder to delete the bundle. Finder shows its own password prompt.
    private static func trashWithFinder(_ app: AppItem) async throws {
        let source = "tell application \"Finder\" to delete (POSIX file \(appleScriptString(app.url.path)))"
        let name = app.name
        let message: String? = await Task.detached(priority: .userInitiated) {
            var info: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&info)
            guard let info else { return nil }
            let code = info[NSAppleScript.errorNumber] as? Int
            if code == -128 { return "" } // User cancelled the password prompt.
            return info[NSAppleScript.errorMessage] as? String ?? String(localized: "Unknown error")
        }.value

        switch message {
        case nil: return
        case ""?: throw CancellationError()
        case let message?: throw Failure.failed(name, message)
        }
    }

    static func appleScriptString(_ text: String) -> String {
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}

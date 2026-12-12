import OSLog

/// Unified logging. View with: `log stream --predicate 'subsystem == "io.github.alexandrfedorenko.categorymac"'`
enum Log {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "io.github.alexandrfedorenko.categorymac"

    static let app = Logger(subsystem: subsystem, category: "app")
    static let storage = Logger(subsystem: subsystem, category: "storage")
}

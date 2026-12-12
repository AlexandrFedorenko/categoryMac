import Foundation

/// Maps App Store category types (`LSApplicationCategoryType`) to folder names.
enum AppCategory {
    private static let prefix = "public.app-category."

    /// English (base) folder names; translations live in `Localizable.strings`.
    private static let names: [String: String] = [
        "developer-tools": "Developer Tools",
        "graphics-design": "Graphics & Design",
        "photography": "Photography",
        "video": "Video",
        "music": "Music",
        "productivity": "Productivity",
        "utilities": "Utilities",
        "social-networking": "Social Networking",
        "entertainment": "Entertainment",
        "education": "Education",
        "business": "Business",
        "finance": "Finance",
        "news": "News",
        "magazines": "News",
        "reference": "Reference",
        "books": "Reference",
        "lifestyle": "Lifestyle",
        "healthcare-fitness": "Health & Fitness",
        "medical": "Health & Fitness",
        "travel": "Travel",
        "navigation": "Travel",
        "weather": "Weather",
        "sports": "Sports",
    ]

    /// Returns the folder name for an app in the user's language, or `nil` if the app has no
    /// recognizable category.
    ///
    /// - Parameters:
    ///   - categoryType: The raw `LSApplicationCategoryType` value from the app's Info.plist.
    ///   - path: The bundle path; apps inside a `Utilities` folder fall back to "Utilities".
    static func folderName(forCategoryType categoryType: String?, path: String) -> String? {
        if let categoryType, categoryType.hasPrefix(prefix) {
            let key = String(categoryType.dropFirst(prefix.count))
            // Covers "games" and all of its sub-genres ("action-games", "puzzle-games", …).
            if key == "games" || key.hasSuffix("-games") { return localized("Games") }
            if let name = names[key] { return localized(name) }
        }
        if path.contains("/Utilities/") { return localized("Utilities") }
        return nil
    }

    private static func localized(_ englishName: String) -> String {
        String(localized: String.LocalizationValue(englishName))
    }
}

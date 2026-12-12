import AppKit

/// Установленное приложение.
struct AppItem: Identifiable, Hashable, Sendable {
    /// Bundle identifier, а если его нет — путь к .app.
    let id: String
    let name: String
    let url: URL
    /// Человекочитаемая категория (из LSApplicationCategoryType), если есть.
    let category: String?
}

/// Папка-категория, созданная пользователем.
struct Folder: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var appIDs: [String]
}

struct Layout: Codable {
    var folders: [Folder] = []
}

enum Categories {
    /// Перевод системных категорий App Store в названия папок.
    static func name(for raw: String?, path: String) -> String? {
        if let raw {
            let key = raw.replacingOccurrences(of: "public.app-category.", with: "")
            if key.hasSuffix("games") { return "Игры" }
            switch key {
            case "developer-tools": return "Разработка"
            case "graphics-design": return "Графика и дизайн"
            case "photography": return "Фото"
            case "video": return "Видео"
            case "music": return "Музыка"
            case "productivity": return "Продуктивность"
            case "utilities": return "Утилиты"
            case "social-networking": return "Общение"
            case "entertainment": return "Развлечения"
            case "education": return "Образование"
            case "business": return "Бизнес"
            case "finance": return "Финансы"
            case "news", "magazines": return "Новости"
            case "reference", "books": return "Справочники"
            case "lifestyle": return "Стиль жизни"
            case "healthcare-fitness", "medical": return "Здоровье"
            case "travel", "navigation": return "Путешествия"
            case "weather": return "Погода"
            case "sports": return "Спорт"
            default: break
            }
        }
        if path.contains("/Utilities/") { return "Утилиты" }
        return nil
    }
}

/// Кэш иконок, чтобы не грузить их заново при каждой перерисовке.
@MainActor
final class IconCache {
    static let shared = IconCache()
    private let cache = NSCache<NSString, NSImage>()

    func icon(for url: URL) -> NSImage {
        let key = url.path as NSString
        if let img = cache.object(forKey: key) { return img }
        let img = NSWorkspace.shared.icon(forFile: url.path)
        img.size = NSSize(width: 128, height: 128)
        cache.setObject(img, forKey: key)
        return img
    }
}

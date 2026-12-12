import SwiftUI

/// Shared sizes for the launcher grid.
enum GridMetrics {
    static let iconSize: CGFloat = 76
    static let tileWidth: CGFloat = 118
    static let tileSpacing: CGFloat = 18
    static let rowSpacing: CGFloat = 26
    static let maxContentWidth: CGFloat = 1240

    static let columns = [
        GridItem(.adaptive(minimum: tileWidth, maximum: tileWidth + 10), spacing: tileSpacing),
    ]
}

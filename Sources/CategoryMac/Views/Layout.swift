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

    /// How many columns an adaptive grid of `width` points shows (SwiftUI's own formula).
    static func columnCount(for width: CGFloat) -> Int {
        max(1, Int((width + tileSpacing) / (tileWidth + tileSpacing)))
    }
}

extension View {
    /// Reports the view's width as a column count, for arrow-key navigation.
    func reportColumnCount(_ update: @escaping (Int) -> Void) -> some View {
        background(
            GeometryReader { geometry in
                Color.clear
                    .onAppear { update(GridMetrics.columnCount(for: geometry.size.width)) }
                    .onChange(of: geometry.size.width) { _, width in
                        update(GridMetrics.columnCount(for: width))
                    }
            }
        )
    }

    /// Highlight for the hovered, selected or drop-target tile.
    func tileBackground(isHovering: Bool, isSelected: Bool, isDropTarget: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        let fill: Double = isDropTarget ? 0.25 : (isSelected ? 0.18 : (isHovering ? 0.12 : 0))
        return background(shape.fill(.white.opacity(fill)))
            .overlay(shape.strokeBorder(.white.opacity(isSelected ? 0.55 : 0), lineWidth: 2))
    }
}

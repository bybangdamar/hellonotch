import CoreGraphics
import Foundation

struct NotchWingLayout {
    let leftItems: [NotchModule]
    let rightItems: [NotchModule]
    let wingWidth: CGFloat
    let totalBarWidth: CGFloat
    let iconSlotWidth: CGFloat
    let itemSpacing: CGFloat
    let needsScrolling: Bool
}

enum NotchLayout {
    static let defaultMinWingWidth: CGFloat = 140
    static let defaultIconSlotWidth: CGFloat = 28
    static let defaultItemSpacing: CGFloat = 3
    static let compactIconSlotWidth: CGFloat = 24
    static let compactItemSpacing: CGFloat = 1
    static let wingHorizontalPadding: CGFloat = 16
    static let settingsSlotWidth: CGFloat = 28
    static let maxScreenWidthRatio: CGFloat = 0.85

    static func computeWingLayout(
        enabledModules: [NotchModule],
        preferredLeftCount: Int,
        physicalNotchWidth: CGFloat,
        minimumExpandedWidth: CGFloat,
        screenWidth: CGFloat
    ) -> NotchWingLayout {
        // Split evenly or honor preferred split (no hardcoded 5-item cap!)
        let clampedSplit = max(0, min(enabledModules.count, preferredLeftCount))
        let leftItems = Array(enabledModules.prefix(clampedSplit))
        let rightItems = Array(enabledModules.dropFirst(clampedSplit))

        let leftCount = CGFloat(leftItems.count)
        let rightTotalSlots = CGFloat(rightItems.count) + 1 // +1 for pinned Settings button
        let maxSideCount = max(leftCount, rightTotalSlots)

        let maxAllowedTotal = max(minimumExpandedWidth, screenWidth * maxScreenWidthRatio)
        let maxAllowedWing = max(defaultMinWingWidth, (maxAllowedTotal - physicalNotchWidth) / 2.0)

        let normalWingWidth = max(
            defaultMinWingWidth,
            maxSideCount * (defaultIconSlotWidth + defaultItemSpacing) + wingHorizontalPadding
        )
        let normalTotalWidth = max(minimumExpandedWidth, physicalNotchWidth + normalWingWidth * 2.0)

        if normalTotalWidth <= maxAllowedTotal {
            let finalWing = max(normalWingWidth, (minimumExpandedWidth - physicalNotchWidth) / 2.0)
            return NotchWingLayout(
                leftItems: leftItems,
                rightItems: rightItems,
                wingWidth: finalWing,
                totalBarWidth: physicalNotchWidth + finalWing * 2.0,
                iconSlotWidth: defaultIconSlotWidth,
                itemSpacing: defaultItemSpacing,
                needsScrolling: false
            )
        }

        // Compact spacing fallback for smaller screens / many modules
        let compactWingWidth = max(
            defaultMinWingWidth,
            maxSideCount * (compactIconSlotWidth + compactItemSpacing) + 10
        )
        let clampedWing = min(compactWingWidth, maxAllowedWing)
        let needsScroll = compactWingWidth > maxAllowedWing

        return NotchWingLayout(
            leftItems: leftItems,
            rightItems: rightItems,
            wingWidth: clampedWing,
            totalBarWidth: physicalNotchWidth + clampedWing * 2.0,
            iconSlotWidth: compactIconSlotWidth,
            itemSpacing: compactItemSpacing,
            needsScrolling: needsScroll
        )
    }
}

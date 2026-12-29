import AppKit
import CoreGraphics
import Foundation

struct NotchMetrics: Equatable {
    let hasPhysicalNotch: Bool
    let screenFrame: NSRect
    let collapsedSize: CGSize
    let topSafeHeight: CGFloat

    static let fallbackPillSize = CGSize(width: 176, height: 28)
    static let fallbackTopMargin: CGFloat = 6
    static let shadowPadding: CGFloat = 24
    static let dragTriggerExtraWidth: CGFloat = 120
    static let dragTriggerHeight: CGFloat = 56
}

enum NotchGeometry {
    static func metrics(for screen: NSScreen?) -> NotchMetrics {
        guard let screen else {
            return NotchMetrics(
                hasPhysicalNotch: false,
                screenFrame: NSRect(x: 0, y: 0, width: 1440, height: 900),
                collapsedSize: NotchMetrics.fallbackPillSize,
                topSafeHeight: 0
            )
        }

        let topInset = screen.safeAreaInsets.top
        if topInset > 0,
           let leftArea = screen.auxiliaryTopLeftArea,
           let rightArea = screen.auxiliaryTopRightArea {
            let notchWidth = max(180, rightArea.minX - leftArea.maxX)
            let notchHeight = max(32, topInset)
            return NotchMetrics(
                hasPhysicalNotch: true,
                screenFrame: screen.frame,
                collapsedSize: CGSize(width: notchWidth, height: notchHeight),
                topSafeHeight: notchHeight
            )
        }

        return NotchMetrics(
            hasPhysicalNotch: false,
            screenFrame: screen.frame,
            collapsedSize: NotchMetrics.fallbackPillSize,
            topSafeHeight: 0
        )
    }

    static func panelFrame(for metrics: NotchMetrics, expandedSize: CGSize) -> NSRect {
        let width = ceil(expandedSize.width + NotchMetrics.shadowPadding * 2)
        let height = ceil(expandedSize.height + NotchMetrics.fallbackTopMargin + NotchMetrics.shadowPadding + 12)
        let x = round(metrics.screenFrame.midX - width / 2)
        // Compute `y` from already-integer `height` so `frame.maxY == metrics.screenFrame.maxY`
        // holds with 0.0pt error even on fractional Retina scaled resolutions.
        let y = metrics.screenFrame.maxY - height
        return NSRect(x: x, y: y, width: width, height: height)
    }

    static func dragTriggerScreenRect(for metrics: NotchMetrics) -> NSRect {
        let width = metrics.collapsedSize.width + NotchMetrics.dragTriggerExtraWidth
        let height = max(metrics.collapsedSize.height + 24, NotchMetrics.dragTriggerHeight)
        let x = metrics.screenFrame.midX - width / 2
        let y = metrics.screenFrame.maxY - height
        return NSRect(x: x, y: y, width: width, height: height)
    }

    static func expandedScreenRect(for metrics: NotchMetrics, expandedSize: CGSize) -> NSRect {
        let topOffset: CGFloat = metrics.hasPhysicalNotch ? 0 : NotchMetrics.fallbackTopMargin
        let x = metrics.screenFrame.midX - expandedSize.width / 2
        let y = metrics.screenFrame.maxY - topOffset - expandedSize.height
        return NSRect(x: x, y: y, width: expandedSize.width, height: expandedSize.height)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        guard let num = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        return num.uint32Value
    }

    static func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        screens.first { $0.displayID == displayID }
    }

    static func screenContainingCursor() -> NSScreen? {
        let loc = NSEvent.mouseLocation
        return screens.first { $0.frame.contains(loc) } ?? screens.first
    }
}

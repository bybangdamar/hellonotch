import CoreGraphics
import Foundation
import SwiftUI

enum SkinMode: String, CaseIterable, Identifiable, Sendable {
    case dark
    case light
    case auto

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .dark:
            return "Dark"
        case .light:
            return "Light"
        case .auto:
            return "Auto"
        }
    }
}

enum GlassEffectMode: String, CaseIterable, Identifiable, Sendable {
    case liquid
    case frosted

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .liquid:
            return "Liquid"
        case .frosted:
            return "Frosted"
        }
    }
}

enum NotchShapeTheme: String, CaseIterable, Identifiable, Sendable {
    case obsidianCapsule
    case stealthMicro
    case cupertinoClassic

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .obsidianCapsule:
            return "Obsidian Capsule"
        case .stealthMicro:
            return "Stealth Micro"
        case .cupertinoClassic:
            return "Cupertino Classic"
        }
    }

    var subtitle: String {
        switch self {
        case .obsidianCapsule:
            return "Floating Dynamic Island pill detached slightly from the top bezel."
        case .stealthMicro:
            return "Ultra-subtle 6px concave micro fillet for a clean, minimal look."
        case .cupertinoClassic:
            return "Classic MacBook Pro concave ears with soft rounded bottom corners."
        }
    }
}

enum NotchOpenTrigger: String, CaseIterable, Identifiable, Sendable {
    case hoverToExpand
    case clickToExpand

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .hoverToExpand:
            return "Hover"
        case .clickToExpand:
            return "Click"
        }
    }

    var descriptionText: String {
        switch self {
        case .hoverToExpand:
            return "Hovering over the notch immediately opens the full panel."
        case .clickToExpand:
            return "Hovering reveals the quick menu bar; click an icon or the notch to expand."
        }
    }
}

enum NotchCloseTrigger: String, CaseIterable, Identifiable, Sendable {
    case cursorExit
    case clickOutside
    case both

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cursorExit:
            return "Cursor Exit"
        case .clickOutside:
            return "Click Outside"
        case .both:
            return "Both"
        }
    }

    var descriptionText: String {
        switch self {
        case .cursorExit:
            return "Closes automatically when the cursor leaves the notch."
        case .clickOutside:
            return "Closes only when you click outside the notch."
        case .both:
            return "Closes when the cursor leaves or when you click outside."
        }
    }

    var closesOnCursorExit: Bool {
        self == .cursorExit || self == .both
    }

    var closesOnClickOutside: Bool {
        self == .clickOutside || self == .both
    }
}

enum DisplaySupportMode: String, CaseIterable, Identifiable, Sendable {
    case allDisplays
    case followCursor
    case primaryDisplayOnly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .allDisplays:
            return "All Displays"
        case .followCursor:
            return "Follow Cursor"
        case .primaryDisplayOnly:
            return "Primary Display Only"
        }
    }

    var descriptionText: String {
        switch self {
        case .allDisplays:
            return "Displays Hello Notch on all connected screens simultaneously."
        case .followCursor:
            return "Automatically moves Hello Notch to the display containing your cursor."
        case .primaryDisplayOnly:
            return "Shows Hello Notch on the primary display and hides it on secondary displays."
        }
    }
}

enum NotchAnimationStyle: String, CaseIterable, Identifiable, Sendable {
    case springBouncy
    case snappy
    case smoothEaseOut
    case elasticLiquid
    case slideDown

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .springBouncy:
            return "Spring Bouncy (Natural bounce)"
        case .snappy:
            return "Snappy (Fast & responsive)"
        case .smoothEaseOut:
            return "Smooth Ease-Out (Smooth, no bounce)"
        case .elasticLiquid:
            return "Elastic Liquid (Dynamic Island feel)"
        case .slideDown:
            return "Slide Down (Crisp & linear)"
        }
    }

    func animation(duration: Double) -> Animation {
        let clamped = max(0.15, min(0.75, duration))
        switch self {
        case .springBouncy:
            return .spring(response: clamped, dampingFraction: 0.72)
        case .snappy:
            return .spring(response: max(0.14, clamped * 0.72), dampingFraction: 0.88)
        case .smoothEaseOut:
            return .easeOut(duration: clamped)
        case .elasticLiquid:
            return .spring(response: clamped * 1.15, dampingFraction: 0.60)
        case .slideDown:
            return .linear(duration: clamped)
        }
    }
}

enum AccentColorPreset: String, CaseIterable, Identifiable, Sendable {
    case system
    case blue
    case purple
    case pink
    case light
    case dark
    case orange
    case green

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system:
            return "System"
        case .blue:
            return "Blue"
        case .purple:
            return "Purple"
        case .pink:
            return "Pink"
        case .light:
            return "Light"
        case .dark:
            return "Dark"
        case .orange:
            return "Orange"
        case .green:
            return "Green"
        }
    }

    var color: Color {
        switch self {
        case .system:
            return .accentColor
        case .blue:
            return Color(red: 0.039, green: 0.518, blue: 1.0)
        case .purple:
            return .purple
        case .pink:
            return .pink
        case .light:
            return .white
        case .dark:
            return Color(white: 0.14)
        case .orange:
            return .orange
        case .green:
            return .green
        }
    }
}

enum GlowColorPreset: String, CaseIterable, Identifiable, Sendable {
    case red
    case orange
    case yellow
    case green
    case tosca
    case cyan
    case blue
    case purple
    case pink
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .red:
            return "Red"
        case .orange:
            return "Orange"
        case .yellow:
            return "Amber"
        case .green:
            return "Green"
        case .tosca:
            return "Tosca"
        case .cyan:
            return "Cyan"
        case .blue:
            return "Blue"
        case .purple:
            return "Purple"
        case .pink:
            return "Pink"
        case .light:
            return "Light"
        case .dark:
            return "Dark"
        }
    }

    var color: Color {
        switch self {
        case .red:
            return .red
        case .orange:
            return .orange
        case .yellow:
            return .yellow
        case .green:
            return .green
        case .tosca:
            return Color(red: 0.0, green: 0.78, blue: 0.74)
        case .cyan:
            return .cyan
        case .blue:
            return Color(red: 0.039, green: 0.518, blue: 1.0)
        case .purple:
            return .purple
        case .pink:
            return .pink
        case .light:
            return .white
        case .dark:
            return Color(white: 0.14)
        }
    }
}

enum ShelfTransferMode: String, CaseIterable, Identifiable, Sendable {
    case copy
    case move

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .copy:
            return "Copy"
        case .move:
            return "Move"
        }
    }
}

enum AutoCleanPolicy: String, CaseIterable, Identifiable, Sendable {
    case never
    case oneHour
    case oneDay
    case onQuit

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .never:
            return "Never"
        case .oneHour:
            return "After 1 hour"
        case .oneDay:
            return "After 24 hours"
        case .onQuit:
            return "On App Quit / Restart"
        }
    }

    var maxAgeSeconds: TimeInterval? {
        switch self {
        case .never, .onQuit:
            return nil
        case .oneHour:
            return 3600
        case .oneDay:
            return 86_400
        }
    }
}

nonisolated enum ClipboardItemCategory: String, CaseIterable, Codable, Sendable {
    case text
    case link
    case image
    case doc

    var displayName: String {
        switch self {
        case .text:
            return "Text"
        case .link:
            return "Link"
        case .image:
            return "Image"
        case .doc:
            return "Doc"
        }
    }

    var systemImage: String {
        switch self {
        case .text:
            return "text.alignleft"
        case .link:
            return "link"
        case .image:
            return "photo"
        case .doc:
            return "doc"
        }
    }
}

enum ClipboardFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case text
    case link
    case image
    case doc

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all:
            return "All"
        case .text:
            return "Text"
        case .link:
            return "Link"
        case .image:
            return "Image"
        case .doc:
            return "Doc"
        }
    }

    func matches(_ category: ClipboardItemCategory) -> Bool {
        switch self {
        case .all:
            return true
        case .text:
            return category == .text
        case .link:
            return category == .link
        case .image:
            return category == .image
        case .doc:
            return category == .doc
        }
    }
}

enum ClipboardViewMode: String, CaseIterable, Identifiable, Sendable {
    case list
    case grid

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .list:
            return "List"
        case .grid:
            return "Grid"
        }
    }

    var systemImage: String {
        switch self {
        case .list:
            return "list.bullet"
        case .grid:
            return "square.grid.2x2"
        }
    }
}

enum GlowAnimationStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case pulse
    case orbit
    case doublePulse
    case shimmer
    case staticGlow

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pulse:
            return "Pulse / Breathe"
        case .orbit:
            return "Orbit / Border Sweep"
        case .doublePulse:
            return "Dual Ripple"
        case .shimmer:
            return "Edge Wave / Shimmer"
        case .staticGlow:
            return "Static Glow"
        }
    }
}

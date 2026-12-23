import Foundation

enum NotchModule: String, CaseIterable, Identifiable, Sendable {
    case shelf
    case clipboard
    case timers
    case teleprompter
    case prayerTimes
    case mirror
    case hydration
    case battery
    case caffeine

    var id: String { rawValue }

    var title: String {
        switch self {
        case .shelf:
            return "Dropzone"
        case .clipboard:
            return "Clipboard"
        case .timers:
            return "Timers"
        case .teleprompter:
            return "Teleprompter"
        case .prayerTimes:
            return "Prayer Times"
        case .mirror:
            return "Mirror"
        case .hydration:
            return "Hydration"
        case .battery:
            return "Battery"
        case .caffeine:
            return "Caffeine"
        }
    }

    var systemImage: String {
        switch self {
        case .shelf:
            return "square.and.arrow.down.on.square"
        case .clipboard:
            return "doc.on.clipboard"
        case .timers:
            return "timer"
        case .teleprompter:
            return "text.alignleft"
        case .prayerTimes:
            return "moon.stars.fill"
        case .mirror:
            return "camera.fill"
        case .hydration:
            return "drop.fill"
        case .battery:
            return "battery.100percent"
        case .caffeine:
            return "cup.and.saucer.fill"
        }
    }

    static var defaultOrder: [NotchModule] {
        [.shelf, .clipboard, .timers, .prayerTimes, .hydration, .teleprompter, .mirror, .caffeine, .battery]
    }
}

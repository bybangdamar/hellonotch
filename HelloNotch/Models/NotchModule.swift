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
    case music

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
        case .music:
            return "Music"
        }
    }

    var systemImage: String {
        switch self {
        case .shelf:
            return "tray.and.arrow.down.fill"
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
            return "battery.100percent.bolt"
        case .caffeine:
            return "cup.and.saucer.fill"
        case .music:
            return "music.note"
        }
    }

    static var defaultOrder: [NotchModule] {
        [.shelf, .clipboard, .timers, .prayerTimes, .hydration, .music, .teleprompter, .mirror, .caffeine, .battery]
    }
}

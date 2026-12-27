import AppKit
import Foundation

/// Plays the bundled custom notification audio (`notif.mp3`), falling back to a system sound if unavailable.
enum NotificationSoundPlayer {
    private static let cachedSound: NSSound? = {
        guard let url = Bundle.main.url(forResource: "notif", withExtension: "mp3") else {
            return nil
        }
        return NSSound(contentsOf: url, byReference: true)
    }()

    @MainActor
    static func play(fallbackSystemSound: NSSound.Name = "Tink") {
        if let sound = cachedSound {
            if sound.isPlaying {
                sound.stop()
            }
            sound.currentTime = 0
            sound.play()
        } else {
            NSSound(named: fallbackSystemSound)?.play()
        }
    }
}

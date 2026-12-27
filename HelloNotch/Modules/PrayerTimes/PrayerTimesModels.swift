import Foundation

enum PrayerCollapsedDisplayMode: String, CaseIterable, Identifiable, Sendable {
    case scheduledTime
    case countdown

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .scheduledTime:
            return "Scheduled Time"
        case .countdown:
            return "Countdown"
        }
    }
}

enum PrayerCalculationMethod: String, CaseIterable, Identifiable, Sendable {
    case kemenagRI = "kemenag_ri"
    case mwl = "mwl"
    case isna = "isna"
    case ummAlQura = "umm_al_qura"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .kemenagRI:
            return "Kemenag RI"
        case .mwl:
            return "MWL"
        case .isna:
            return "ISNA"
        case .ummAlQura:
            return "Umm al-Qura"
        }
    }

    var fullName: String {
        switch self {
        case .kemenagRI:
            return "Kemenag RI"
        case .mwl:
            return "MWL (Muslim World League)"
        case .isna:
            return "ISNA (Islamic Society of North America)"
        case .ummAlQura:
            return "Umm al-Qura"
        }
    }

    var methodDescription: String {
        switch self {
        case .kemenagRI:
            return "Uses a 20° Fajr angle and 18° Isha angle. Standard calculation method in Indonesia."
        case .mwl:
            return "Uses an 18° Fajr angle and 17° Isha angle. Widely used in Europe and international regions."
        case .isna:
            return "Uses a 15° Fajr angle and 15° Isha angle. Standard calculation method in North America."
        case .ummAlQura:
            return "Uses an 18.5° Fajr angle, with Isha set 90 minutes after Maghrib (120 minutes during Ramadan). Standard in Saudi Arabia."
        }
    }

    var fajrAngle: Double {
        switch self {
        case .kemenagRI:
            return 20.0
        case .mwl:
            return 18.0
        case .isna:
            return 15.0
        case .ummAlQura:
            return 18.5
        }
    }

    var ishaAngle: Double? {
        switch self {
        case .kemenagRI:
            return 18.0
        case .mwl:
            return 17.0
        case .isna:
            return 15.0
        case .ummAlQura:
            return nil
        }
    }

    /// Fixed minutes after Maghrib when ishaAngle is nil (Umm al-Qura).
    var ishaMinutesAfterMaghrib: Double? {
        switch self {
        case .ummAlQura:
            return 90.0
        default:
            return nil
        }
    }

    /// Optional safety buffer (ihtiyat) in minutes added to computed prayer times.
    var safetyMinutes: Double {
        switch self {
        case .kemenagRI:
            return 2.0
        default:
            return 0.0
        }
    }
}

enum PrayerName: String, CaseIterable, Identifiable, Sendable {
    case fajr
    case sunrise
    case dhuhr
    case asr
    case maghrib
    case isha

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fajr:
            return "Fajr"
        case .sunrise:
            return "Sunrise"
        case .dhuhr:
            return "Dhuhr"
        case .asr:
            return "Asr"
        case .maghrib:
            return "Maghrib"
        case .isha:
            return "Isha"
        }
    }

    var systemImage: String {
        switch self {
        case .fajr:
            return "sunrise.fill"
        case .sunrise:
            return "sun.horizon.fill"
        case .dhuhr:
            return "sun.max.fill"
        case .asr:
            return "sun.min.fill"
        case .maghrib:
            return "sunset.fill"
        case .isha:
            return "moon.stars.fill"
        }
    }

    var isObligatoryPrayer: Bool {
        self != .sunrise
    }
}

struct PrayerEntry: Identifiable, Equatable, Sendable {
    let prayer: PrayerName
    let date: Date
    let formattedTime: String

    var id: String { prayer.id }
}

struct PrayerCity: Identifiable, Hashable, Sendable {
    let name: String
    let country: String
    let latitude: Double
    let longitude: Double
    let timeZoneIdentifier: String

    var id: String { "\(name)|\(country)" }

    var displayLabel: String {
        "\(name), \(country)"
    }

    var timeZone: TimeZone {
        TimeZone(identifier: timeZoneIdentifier) ?? .current
    }

    static let defaultCity = PrayerCity(
        name: "Kota Jakarta Pusat",
        country: "DKI Jakarta",
        latitude: -6.1865,
        longitude: 106.8341,
        timeZoneIdentifier: "Asia/Jakarta"
    )

    private struct RawCity: Decodable {
        let name: String
        let province: String
        let latitude: Double
        let longitude: Double
        let timeZoneIdentifier: String
    }

    /// Loads the bundled city list on demand without retaining all 243 entries in static RAM.
    static func loadAllCities() -> [PrayerCity] {
        guard let url = Bundle.main.url(forResource: "indonesia_cities", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([RawCity].self, from: data),
              !decoded.isEmpty else {
            return [defaultCity]
        }
        return decoded.map {
            PrayerCity(
                name: $0.name,
                country: $0.province,
                latitude: $0.latitude,
                longitude: $0.longitude,
                timeZoneIdentifier: $0.timeZoneIdentifier
            )
        }
    }
}

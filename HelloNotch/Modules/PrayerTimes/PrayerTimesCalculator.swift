import Foundation

/// Pure Swift, 100% offline astronomical prayer time calculator.
/// Uses Julian Date, solar declination, equation of time, and hour angles.
struct PrayerTimesCalculator {
    static func calculateSchedule(
        for date: Date,
        latitude: Double,
        longitude: Double,
        timeZone: TimeZone,
        method: PrayerCalculationMethod
    ) -> [PrayerEntry] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        let components = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = components.year,
              let month = components.month,
              let day = components.day,
              let startOfDay = calendar.date(from: DateComponents(year: year, month: month, day: day)) else {
            return []
        }

        let jd = julianDate(year: year, month: month, day: day) - longitude / (15.0 * 24.0)
        let tzHours = Double(timeZone.secondsFromGMT(for: startOfDay)) / 3600.0

        // Solar position at noon approximation
        let solarNoonPosition = sunPosition(jd: jd + 0.5)
        let dhuhrHours = fixHour(12.0 + tzHours - longitude / 15.0 - solarNoonPosition.equationOfTime)

        let sunriseAngle = 0.833 // standard atmospheric refraction + solar radius
        let fajrHours = computeTime(
            angle: method.fajrAngle,
            latitude: latitude,
            longitude: longitude,
            tzHours: tzHours,
            jd: jd,
            isMorning: true
        )
        let sunriseHours = computeTime(
            angle: sunriseAngle,
            latitude: latitude,
            longitude: longitude,
            tzHours: tzHours,
            jd: jd,
            isMorning: true
        )
        let asrHours = computeAsrTime(
            shadowFactor: 1.0, // Standard Shafi'i / Kemenag / MWL / ISNA / Umm al-Qura
            latitude: latitude,
            longitude: longitude,
            tzHours: tzHours,
            jd: jd
        )
        let maghribHours = computeTime(
            angle: sunriseAngle,
            latitude: latitude,
            longitude: longitude,
            tzHours: tzHours,
            jd: jd,
            isMorning: false
        )

        let ishaHours: Double
        if let ishaAngle = method.ishaAngle {
            ishaHours = computeTime(
                angle: ishaAngle,
                latitude: latitude,
                longitude: longitude,
                tzHours: tzHours,
                jd: jd,
                isMorning: false
            )
        } else {
            ishaHours = maghribHours + (method.ishaMinutesAfterMaghrib ?? 90.0) / 60.0
        }

        let bufferHours = method.safetyMinutes / 60.0
        let rawTimes: [(PrayerName, Double)] = [
            (.fajr, fajrHours + bufferHours),
            (.sunrise, sunriseHours),
            (.dhuhr, dhuhrHours + bufferHours),
            (.asr, asrHours + bufferHours),
            (.maghrib, maghribHours + bufferHours),
            (.isha, ishaHours + bufferHours)
        ]

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        formatter.timeZone = timeZone

        return rawTimes.compactMap { prayer, hours in
            guard hours.isFinite else { return nil }
            let totalSeconds = (hours * 3600.0).rounded()
            let entryDate = startOfDay.addingTimeInterval(totalSeconds)
            return PrayerEntry(
                prayer: prayer,
                date: entryDate,
                formattedTime: formatter.string(from: entryDate)
            )
        }
    }

    // MARK: - Astronomical Helpers

    private static func julianDate(year: Int, month: Int, day: Int) -> Double {
        var y = Double(year)
        var m = Double(month)
        let d = Double(day)
        if m <= 2 {
            y -= 1
            m += 12
        }
        let a = floor(y / 100.0)
        let b = 2.0 - a + floor(a / 4.0)
        return floor(365.25 * (y + 4716.0)) + floor(30.6001 * (m + 1.0)) + d + b - 1524.5
    }

    private static func sunPosition(jd: Double) -> (declination: Double, equationOfTime: Double) {
        let d = jd - 2451545.0
        let g = fixAngle(357.529 + 0.98560028 * d)
        let q = fixAngle(280.459 + 0.98564736 * d)
        let l = fixAngle(q + 1.915 * dsin(g) + 0.020 * dsin(2.0 * g))

        let e = 23.439 - 0.00000036 * d
        let ra = darctan2(dcos(e) * dsin(l), dcos(l)) / 15.0
        let eqt = q / 15.0 - fixHour(ra)
        let decl = darcsin(dsin(e) * dsin(l))
        return (decl, eqt)
    }

    private static func computeTime(
        angle: Double,
        latitude: Double,
        longitude: Double,
        tzHours: Double,
        jd: Double,
        isMorning: Bool
    ) -> Double {
        let approxOffset = isMorning ? 0.25 : 0.75
        let pos = sunPosition(jd: jd + approxOffset)
        let midDay = fixHour(12.0 + tzHours - longitude / 15.0 - pos.equationOfTime)

        let numerator = -dsin(angle) - dsin(latitude) * dsin(pos.declination)
        let denominator = dcos(latitude) * dcos(pos.declination)
        let ratio = max(-1.0, min(1.0, numerator / denominator))
        let hourAngle = darccos(ratio) / 15.0

        return midDay + (isMorning ? -hourAngle : hourAngle)
    }

    private static func computeAsrTime(
        shadowFactor: Double,
        latitude: Double,
        longitude: Double,
        tzHours: Double,
        jd: Double
    ) -> Double {
        let pos = sunPosition(jd: jd + 0.55)
        let midDay = fixHour(12.0 + tzHours - longitude / 15.0 - pos.equationOfTime)
        let angle = -darccot(shadowFactor + dtan(abs(latitude - pos.declination)))

        let numerator = -dsin(angle) - dsin(latitude) * dsin(pos.declination)
        let denominator = dcos(latitude) * dcos(pos.declination)
        let ratio = max(-1.0, min(1.0, numerator / denominator))
        let hourAngle = darccos(ratio) / 15.0

        return midDay + hourAngle
    }

    // MARK: - Degree Trig Helpers

    private static func degToRad(_ d: Double) -> Double { d * .pi / 180.0 }
    private static func radToDeg(_ r: Double) -> Double { r * 180.0 / .pi }

    private static func dsin(_ d: Double) -> Double { sin(degToRad(d)) }
    private static func dcos(_ d: Double) -> Double { cos(degToRad(d)) }
    private static func dtan(_ d: Double) -> Double { tan(degToRad(d)) }
    private static func darcsin(_ x: Double) -> Double { radToDeg(asin(x)) }
    private static func darccos(_ x: Double) -> Double { radToDeg(acos(x)) }
    private static func darctan2(_ y: Double, _ x: Double) -> Double { radToDeg(atan2(y, x)) }
    private static func darccot(_ x: Double) -> Double { radToDeg(atan(1.0 / x)) }

    private static func fixAngle(_ a: Double) -> Double {
        let r = a - 360.0 * floor(a / 360.0)
        return r < 0 ? r + 360.0 : r
    }

    private static func fixHour(_ h: Double) -> Double {
        let r = h - 24.0 * floor(h / 24.0)
        return r < 0 ? r + 24.0 : r
    }
}

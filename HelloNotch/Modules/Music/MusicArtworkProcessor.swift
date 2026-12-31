import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI

nonisolated struct ProcessedArtwork: @unchecked Sendable {
    let fullImage: NSImage
    let miniImage: NSImage
    let dominantAccent: Color?
    let backdropColors: [Color]
    let originalMaxDimension: Int
}

nonisolated enum MusicArtworkProcessor {
    static let maxRawArtworkBytes = 8 * 1024 * 1024
    static let fullMaxPixelSize = 640
    static let miniMaxPixelSize = 64

    static func decodeMiniOnly(from data: Data) -> (miniImage: NSImage, dominantAccent: Color?, backdropColors: [Color], originalMaxDimension: Int)? {
        guard !data.isEmpty, data.count <= maxRawArtworkBytes else { return nil }

        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            return nil
        }

        var originalMaxDimension = 0
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            let w = props[kCGImagePropertyPixelWidth] as? Int ?? 0
            let h = props[kCGImagePropertyPixelHeight] as? Int ?? 0
            originalMaxDimension = max(w, h)
        }

        guard let miniCG = makeThumbnail(from: source, maxPixelSize: miniMaxPixelSize) else {
            return nil
        }

        if originalMaxDimension == 0 {
            originalMaxDimension = max(miniCG.width, miniCG.height)
        }

        let miniImage = NSImage(
            cgImage: miniCG,
            size: NSSize(width: miniCG.width, height: miniCG.height)
        )
        let palette = extractPalette(from: miniCG)

        return (
            miniImage: miniImage,
            dominantAccent: palette.dominantAccent,
            backdropColors: palette.backdropColors,
            originalMaxDimension: originalMaxDimension
        )
    }

    static func decodeFullImage(from data: Data) -> NSImage? {
        guard !data.isEmpty, data.count <= maxRawArtworkBytes else { return nil }

        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary),
              let fullCG = makeThumbnail(from: source, maxPixelSize: fullMaxPixelSize) else {
            return nil
        }

        return NSImage(
            cgImage: fullCG,
            size: NSSize(width: fullCG.width, height: fullCG.height)
        )
    }

    static func decode(from data: Data) -> ProcessedArtwork? {
        guard !data.isEmpty, data.count <= maxRawArtworkBytes else { return nil }

        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            return nil
        }

        var originalMaxDimension = 0
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            let w = props[kCGImagePropertyPixelWidth] as? Int ?? 0
            let h = props[kCGImagePropertyPixelHeight] as? Int ?? 0
            originalMaxDimension = max(w, h)
        }

        guard let fullCG = makeThumbnail(from: source, maxPixelSize: fullMaxPixelSize),
              let miniCG = makeThumbnail(from: source, maxPixelSize: miniMaxPixelSize) else {
            return nil
        }

        if originalMaxDimension == 0 {
            originalMaxDimension = max(fullCG.width, fullCG.height)
        }

        let fullImage = NSImage(
            cgImage: fullCG,
            size: NSSize(width: fullCG.width, height: fullCG.height)
        )
        let miniImage = NSImage(
            cgImage: miniCG,
            size: NSSize(width: miniCG.width, height: miniCG.height)
        )
        let palette = extractPalette(from: miniCG)

        return ProcessedArtwork(
            fullImage: fullImage,
            miniImage: miniImage,
            dominantAccent: palette.dominantAccent,
            backdropColors: palette.backdropColors,
            originalMaxDimension: originalMaxDimension
        )
    }

    private static func makeThumbnail(from source: CGImageSource, maxPixelSize: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func extractPalette(from image: CGImage) -> (dominantAccent: Color?, backdropColors: [Color]) {
        let dimension = 12
        let bytesPerPixel = 4
        let bytesPerRow = dimension * bytesPerPixel
        var buffer = [UInt8](repeating: 0, count: dimension * bytesPerRow)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: &buffer,
                  width: dimension,
                  height: dimension,
                  bitsPerComponent: 8,
                  bytesPerRow: bytesPerRow,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
              ) else {
            return (nil, [])
        }

        context.interpolationQuality = .low
        context.draw(image, in: CGRect(x: 0, y: 0, width: dimension, height: dimension))

        var weightedR: Double = 0
        var weightedG: Double = 0
        var weightedB: Double = 0
        var weightedSatSum: Double = 0
        var totalWeight: Double = 0

        // 12 hue buckets for selecting a primary and distinct secondary backdrop color.
        var bucketWeight = [Double](repeating: 0, count: 12)
        var bucketR = [Double](repeating: 0, count: 12)
        var bucketG = [Double](repeating: 0, count: 12)
        var bucketB = [Double](repeating: 0, count: 12)

        for idx in stride(from: 0, to: buffer.count, by: bytesPerPixel) {
            let a = buffer[idx + 3]
            guard a >= 128 else { continue }

            let alphaScale = Double(a) / 255.0
            let r = min(1.0, max(0.0, (Double(buffer[idx]) / 255.0) / max(0.001, alphaScale)))
            let g = min(1.0, max(0.0, (Double(buffer[idx + 1]) / 255.0) / max(0.001, alphaScale)))
            let b = min(1.0, max(0.0, (Double(buffer[idx + 2]) / 255.0) / max(0.001, alphaScale)))

            let lum = 0.299 * r + 0.587 * g + 0.114 * b
            guard lum >= 0.10, lum <= 0.92 else { continue }

            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let delta = maxC - minC
            let sat = maxC > 0 ? delta / maxC : 0

            let weight = (sat + 0.15) * (1.0 - abs(lum - 0.55))
            guard weight > 0 else { continue }

            weightedR += r * weight
            weightedG += g * weight
            weightedB += b * weight
            weightedSatSum += sat * weight
            totalWeight += weight

            if sat >= 0.08 {
                let hue = computeHue(r: r, g: g, b: b, maxC: maxC, delta: delta)
                let bucket = min(11, max(0, Int(hue * 12)))
                bucketWeight[bucket] += weight
                bucketR[bucket] += r * weight
                bucketG[bucket] += g * weight
                bucketB[bucket] += b * weight
            }
        }

        guard totalWeight > 0.25 else { return (nil, []) }

        let avgSat = weightedSatSum / totalWeight
        guard avgSat >= 0.08 else { return (nil, []) }

        let r = weightedR / totalWeight
        let g = weightedG / totalWeight
        let b = weightedB / totalWeight

        let primaryRGB = normalizedAccentRGB(r: r, g: g, b: b, minSat: 0.38, maxSat: 0.82, minVal: 0.58, maxVal: 0.95)
        let dominantColor = Color(.sRGB, red: primaryRGB.r, green: primaryRGB.g, blue: primaryRGB.b, opacity: 1.0)

        // Pick primary hue bucket & most distinct secondary hue bucket for Sing Mode backdrop.
        let primaryBucket = bucketWeight.enumerated().max(by: { $0.element < $1.element })?.offset
        var secondaryRGB: (r: Double, g: Double, b: Double)?
        if let pIdx = primaryBucket, bucketWeight[pIdx] > 0 {
            var bestSecondaryIdx: Int?
            var bestScore: Double = 0
            for idx in 0..<12 where bucketWeight[idx] > 0.08 {
                let rawDist = abs(idx - pIdx)
                let circularDist = min(rawDist, 12 - rawDist)
                guard circularDist >= 2 else { continue }
                let score = bucketWeight[idx] * (1.0 + Double(circularDist) * 0.15)
                if score > bestScore {
                    bestScore = score
                    bestSecondaryIdx = idx
                }
            }
            if let sIdx = bestSecondaryIdx {
                let sw = bucketWeight[sIdx]
                secondaryRGB = normalizedAccentRGB(
                    r: bucketR[sIdx] / sw,
                    g: bucketG[sIdx] / sw,
                    b: bucketB[sIdx] / sw,
                    minSat: 0.32,
                    maxSat: 0.72,
                    minVal: 0.34,
                    maxVal: 0.68
                )
            }
        }

        let backdropPrimary = Color(
            .sRGB,
            red: primaryRGB.r * 0.72,
            green: primaryRGB.g * 0.72,
            blue: primaryRGB.b * 0.76,
            opacity: 1.0
        )
        let backdropSecondary: Color
        if let secondaryRGB {
            backdropSecondary = Color(.sRGB, red: secondaryRGB.r, green: secondaryRGB.g, blue: secondaryRGB.b, opacity: 1.0)
        } else {
            backdropSecondary = Color(
                .sRGB,
                red: primaryRGB.r * 0.48,
                green: primaryRGB.g * 0.46,
                blue: min(1.0, primaryRGB.b * 0.58 + 0.06),
                opacity: 1.0
            )
        }
        let backdropDeep = Color(
            .sRGB,
            red: primaryRGB.r * 0.20,
            green: primaryRGB.g * 0.20,
            blue: primaryRGB.b * 0.26,
            opacity: 1.0
        )

        return (dominantColor, [backdropPrimary, backdropSecondary, backdropDeep])
    }

    private static func computeHue(r: Double, g: Double, b: Double, maxC: Double, delta: Double) -> Double {
        guard delta > 0.0001 else { return 0 }
        var hue: Double
        if maxC == r {
            hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
        } else if maxC == g {
            hue = ((b - r) / delta) + 2
        } else {
            hue = ((r - g) / delta) + 4
        }
        hue /= 6
        if hue < 0 { hue += 1 }
        return hue
    }

    private static func normalizedAccentRGB(
        r: Double,
        g: Double,
        b: Double,
        minSat: Double,
        maxSat: Double,
        minVal: Double,
        maxVal: Double
    ) -> (r: Double, g: Double, b: Double) {
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let delta = maxC - minC
        let hue = computeHue(r: r, g: g, b: b, maxC: maxC, delta: delta)
        let sat = min(maxSat, max(minSat, maxC > 0 ? (delta / maxC) * 1.15 : 0))
        let val = min(maxVal, max(minVal, maxC * 1.10))

        let c = val * sat
        let x = c * (1 - abs((hue * 6).truncatingRemainder(dividingBy: 2) - 1))
        let m = val - c
        let sector = Int(hue * 6) % 6
        switch sector {
        case 0: return (c + m, x + m, m)
        case 1: return (x + m, c + m, m)
        case 2: return (m, c + m, x + m)
        case 3: return (m, x + m, c + m)
        case 4: return (x + m, m, c + m)
        default: return (c + m, m, x + m)
        }
    }
}

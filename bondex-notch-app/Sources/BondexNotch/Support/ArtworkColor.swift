import AppKit
import SwiftUI

/// Extracts a rich, dark-UI-readable ambient tint from album artwork so the
/// Music and Home media cards gently reflect the currently playing track.
///
/// Downsamples into a tiny 12×12 sRGB bitmap once per `NSImage` instance and
/// caches the result by object identity, so repeated SwiftUI body evaluations
/// cost a single dictionary lookup and zero image work.
@MainActor
enum ArtworkColor {

    /// Weak-key map so freed `NSImage` addresses never collide with future
    /// artwork instances and memory is reclaimed automatically.
    private static let cache = NSMapTable<NSImage, NSColor>.weakToStrongObjects()

    static func ambientColor(for image: NSImage?, fallback: Color) -> Color {
        guard let image else { return fallback }
        if let cached = cache.object(forKey: image) {
            return Color(nsColor: cached)
        }

        let extracted = extract(from: image)
        if let extracted {
            cache.setObject(extracted, forKey: image)
            return Color(nsColor: extracted)
        }
        return fallback
    }

    private static func extract(from image: NSImage) -> NSColor? {
        let sampleSize = 12
        var pixels = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        let rendered: Bool = pixels.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: sampleSize,
                      height: sampleSize,
                      bitsPerComponent: 8,
                      bytesPerRow: sampleSize * 4,
                      space: colorSpace,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  )
            else {
                return false
            }
            context.interpolationQuality = .low
            let rect = CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            image.draw(in: rect, from: .zero, operation: .copy, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        guard rendered else { return nil }

        // Accumulate chromatic pixels weighted by saturation and mid-tone
        // luminance so vibrant cover colors win over black/white borders.
        var weightedR = 0.0
        var weightedG = 0.0
        var weightedB = 0.0
        var totalWeight = 0.0

        for index in stride(from: 0, to: pixels.count, by: 4) {
            let alpha = Double(pixels[index + 3]) / 255.0
            guard alpha > 0.35 else { continue }
            let r = Double(pixels[index]) / 255.0
            let g = Double(pixels[index + 1]) / 255.0
            let b = Double(pixels[index + 2]) / 255.0

            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let delta = maxC - minC
            let saturation = maxC > 0 ? delta / maxC : 0
            let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b

            // Skip near-black and near-white pixels; boost chromatic accents.
            guard luminance > 0.08, luminance < 0.92 else { continue }
            let weight = pow(saturation, 1.6) * (0.35 + 0.65 * (1.0 - abs(luminance - 0.55)))
            guard weight > 0.04 else { continue }

            weightedR += r * weight
            weightedG += g * weight
            weightedB += b * weight
            totalWeight += weight
        }

        guard totalWeight > 0.25 else { return nil }
        let avgR = CGFloat(weightedR / totalWeight)
        let avgG = CGFloat(weightedG / totalWeight)
        let avgB = CGFloat(weightedB / totalWeight)

        let nsColor = NSColor(srgbRed: avgR, green: avgG, blue: avgB, alpha: 1)
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 1
        nsColor.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)

        // Normalize for dark obsidian glass: crisp, luminous, never neon-garish
        // and never muddy brown/grey.
        let tunedSaturation = min(max(saturation, 0.42), 0.78)
        let tunedBrightness = min(max(brightness, 0.68), 0.94)
        return NSColor(
            hue: hue,
            saturation: tunedSaturation,
            brightness: tunedBrightness,
            alpha: 1
        )
    }
}

import AppKit
import CoreGraphics

/// Renders Moshi's PrismUI V3 macOS icon:
/// Authentic macOS Dark Mode graphite squircle with PrismUI V3 atmospheric wash
/// (ice-blue -> mist -> warm amber) and a flowing Apple "hello"-style cursive lowercase 'm'
/// crafted in seamless 3D machined brushed chrome.
enum AppIconRenderer {
    private static func pt(_ x: CGFloat, _ y: CGFloat, in rect: CGRect) -> CGPoint {
        let sx = rect.width / 64.0
        let sy = rect.height / 64.0
        return CGPoint(x: rect.minX + x * sx, y: rect.minY + (64.0 - y) * sy)
    }

    /// Builds a continuous, flowing Apple "hello"-inspired handwritten lowercase cursive 'm'
    /// with 3 balanced arches (a subtle top-left shoulder lead-in, 3 smooth slanted stems,
    /// and a joyful upward calligraphic exit flourish) in a 64x64 grid (y=0 top, y=64 bottom).
    static func cursiveMPath(in rect: CGRect) -> CGPath {
        let p = CGMutablePath()

        // Graceful top-left entry curl sweeping into the first crest
        p.move(to: pt(10.2, 27.6, in: rect))
        p.addCurve(
            to: pt(17.8, 22.8, in: rect),
            control1: pt(12.2, 24.0, in: rect),
            control2: pt(15.2, 22.6, in: rect)
        )

        // First stem gliding smoothly down-left with classic cursive italic tilt
        p.addCurve(
            to: pt(14.8, 42.2, in: rect),
            control1: pt(19.6, 23.0, in: rect),
            control2: pt(17.2, 34.4, in: rect)
        )

        // Smooth rebound up into the second (middle) arch
        p.addCurve(
            to: pt(29.8, 22.4, in: rect),
            control1: pt(17.6, 33.0, in: rect),
            control2: pt(23.8, 22.4, in: rect)
        )

        // Second stem gliding down cleanly
        p.addCurve(
            to: pt(27.8, 42.2, in: rect),
            control1: pt(33.2, 22.4, in: rect),
            control2: pt(30.4, 34.0, in: rect)
        )

        // Smooth rebound up into the third (right) arch
        p.addCurve(
            to: pt(42.4, 22.8, in: rect),
            control1: pt(30.6, 33.2, in: rect),
            control2: pt(36.6, 22.8, in: rect)
        )

        // Third stem gliding down and sweeping into the signature Apple "hello" upward exit tail
        p.addCurve(
            to: pt(43.2, 41.0, in: rect),
            control1: pt(45.6, 22.8, in: rect),
            control2: pt(41.4, 36.2, in: rect)
        )
        p.addCurve(
            to: pt(54.0, 33.4, in: rect),
            control1: pt(45.2, 44.8, in: rect),
            control2: pt(50.8, 39.4, in: rect)
        )

        return p
    }

    static func renderIcon(size: CGFloat, padded: Bool = true) -> NSImage {
        let nsSize = NSSize(width: size, height: size)
        return NSImage(size: nsSize, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)
            ctx.interpolationQuality = .high

            let inset = padded ? rect.width * 0.0975 : 0.5
            let tileRect = rect.insetBy(dx: inset, dy: inset)
            let cornerR = tileRect.width * 0.225
            let bgPath = CGPath(roundedRect: tileRect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)
            let s = tileRect.width / 64.0

            // Outer macOS icon drop shadow
            if padded {
                ctx.saveGState()
                ctx.setShadow(
                    offset: CGSize(width: 0, height: -rect.width * 0.020),
                    blur: rect.width * 0.038,
                    color: CGColor(colorSpace: cs, components: [0.0, 0.0, 0.0, 0.58])!
                )
                ctx.addPath(bgPath)
                ctx.setFillColor(CGColor(colorSpace: cs, components: [0.11, 0.11, 0.12, 1.0])!)
                ctx.fillPath()
                ctx.restoreGState()
            }

            ctx.saveGState()
            ctx.addPath(bgPath)
            ctx.clip()

            // 1. Authentic PrismUI V3 Dark Mode graphite base (#2E2E31 -> #202022 -> #141416)
            let bgCols = [
                CGColor(colorSpace: cs, components: [0.180, 0.180, 0.192, 1.0])!,
                CGColor(colorSpace: cs, components: [0.125, 0.125, 0.133, 1.0])!,
                CGColor(colorSpace: cs, components: [0.078, 0.078, 0.086, 1.0])!
            ] as CFArray
            let bgGrad = CGGradient(colorsSpace: cs, colors: bgCols, locations: [0.0, 0.52, 1.0])!
            ctx.drawLinearGradient(
                bgGrad,
                start: CGPoint(x: tileRect.midX, y: tileRect.maxY),
                end: CGPoint(x: tileRect.midX, y: tileRect.minY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )

            // 2. Soft overhead satin sheen
            let sheenCenter = CGPoint(x: tileRect.midX, y: tileRect.maxY - tileRect.height * 0.12)
            let sheenCols = [
                CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.085])!,
                CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.02])!,
                CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.00])!
            ] as CFArray
            let sheen = CGGradient(colorsSpace: cs, colors: sheenCols, locations: [0.0, 0.45, 1.0])!
            ctx.drawRadialGradient(
                sheen,
                startCenter: sheenCenter, startRadius: 0,
                endCenter: sheenCenter, endRadius: tileRect.width * 0.65,
                options: [.drawsAfterEndLocation]
            )

            // 3. PrismUI V3 bottom atmospheric gradient wash (ice-blue -> mist -> warm amber)
            let leftGlowCenter = CGPoint(x: tileRect.minX + tileRect.width * 0.22, y: tileRect.minY - tileRect.height * 0.02)
            let leftGlowCols = [
                CGColor(colorSpace: cs, components: [0.29, 0.66, 1.00, 0.28])!,
                CGColor(colorSpace: cs, components: [0.29, 0.66, 1.00, 0.10])!,
                CGColor(colorSpace: cs, components: [0.29, 0.66, 1.00, 0.00])!
            ] as CFArray
            let leftGlow = CGGradient(colorsSpace: cs, colors: leftGlowCols, locations: [0.0, 0.48, 1.0])!
            ctx.drawRadialGradient(
                leftGlow,
                startCenter: leftGlowCenter, startRadius: 0,
                endCenter: leftGlowCenter, endRadius: tileRect.width * 0.56,
                options: [.drawsAfterEndLocation]
            )

            let midGlowCenter = CGPoint(x: tileRect.midX, y: tileRect.minY - tileRect.height * 0.04)
            let midGlowCols = [
                CGColor(colorSpace: cs, components: [0.88, 0.93, 1.00, 0.13])!,
                CGColor(colorSpace: cs, components: [0.88, 0.93, 1.00, 0.00])!
            ] as CFArray
            let midGlow = CGGradient(colorsSpace: cs, colors: midGlowCols, locations: [0.0, 1.0])!
            ctx.drawRadialGradient(
                midGlow,
                startCenter: midGlowCenter, startRadius: 0,
                endCenter: midGlowCenter, endRadius: tileRect.width * 0.40,
                options: [.drawsAfterEndLocation]
            )

            let rightGlowCenter = CGPoint(x: tileRect.maxX - tileRect.width * 0.22, y: tileRect.minY - tileRect.height * 0.02)
            let rightGlowCols = [
                CGColor(colorSpace: cs, components: [0.95, 0.57, 0.24, 0.28])!,
                CGColor(colorSpace: cs, components: [0.95, 0.57, 0.24, 0.10])!,
                CGColor(colorSpace: cs, components: [0.95, 0.57, 0.24, 0.00])!
            ] as CFArray
            let rightGlow = CGGradient(colorsSpace: cs, colors: rightGlowCols, locations: [0.0, 0.48, 1.0])!
            ctx.drawRadialGradient(
                rightGlow,
                startCenter: rightGlowCenter, startRadius: 0,
                endCenter: rightGlowCenter, endRadius: tileRect.width * 0.56,
                options: [.drawsAfterEndLocation]
            )

            // 4. Seamless 3D machined brushed-chrome Apple "hello"-style cursive 'm'
            // Rendered via transparency-layer compositing so self-overlapping curves have ZERO seam artifacts!
            let centerline = cursiveMPath(in: tileRect)
            let strokeW = 4.85 * s

            func strokeM(_ width: CGFloat, color: CGColor) {
                ctx.addPath(centerline)
                ctx.setLineWidth(width)
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)
                ctx.setStrokeColor(color)
                ctx.strokePath()
            }

            // 4a. Deep contact drop shadow
            ctx.saveGState()
            ctx.setShadow(
                offset: CGSize(width: 0.6 * s, height: -3.2 * s),
                blur: 5.4 * s,
                color: CGColor(colorSpace: cs, components: [0.0, 0.0, 0.0, 0.74])!
            )
            strokeM(strokeW, color: CGColor(colorSpace: cs, components: [0.08, 0.08, 0.09, 1.0])!)
            ctx.restoreGState()

            // 4b. 3D metallic thickness extrusion underneath
            ctx.saveGState()
            ctx.translateBy(x: 0.42 * s, y: -1.35 * s)
            strokeM(strokeW, color: CGColor(colorSpace: cs, components: [0.27, 0.27, 0.31, 1.0])!)
            ctx.restoreGState()

            // 4c. Seamless brushed-chrome face inside a transparency layer (zero internal intersections)
            ctx.saveGState()
            ctx.beginTransparencyLayer(in: tileRect, auxiliaryInfo: nil)
            // Outer specular rim base (slightly brighter top edge)
            strokeM(strokeW, color: CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 1.0])!)
            ctx.setBlendMode(.sourceIn)
            let chromeCols = [
                CGColor(colorSpace: cs, components: [1.000, 1.000, 1.000, 1.0])!,
                CGColor(colorSpace: cs, components: [0.895, 0.902, 0.924, 1.0])!,
                CGColor(colorSpace: cs, components: [0.640, 0.648, 0.684, 1.0])!
            ] as CFArray
            let chromeGrad = CGGradient(colorsSpace: cs, colors: chromeCols, locations: [0.0, 0.48, 1.0])!
            ctx.drawLinearGradient(
                chromeGrad,
                start: pt(26, 18, in: tileRect),
                end: pt(38, 46, in: tileRect),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            ctx.endTransparencyLayer()
            ctx.restoreGState()

            // 4d. Subtle recessed machined face + bright top-edge specular bevel (no seam lines!)
            ctx.saveGState()
            ctx.beginTransparencyLayer(in: tileRect, auxiliaryInfo: nil)
            strokeM(strokeW, color: CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 1.0])!)
            ctx.setBlendMode(.sourceIn)
            ctx.translateBy(x: 0.0, y: -0.65 * s)
            strokeM(strokeW * 0.80, color: CGColor(colorSpace: cs, components: [0.82, 0.83, 0.87, 0.28])!)
            ctx.endTransparencyLayer()
            ctx.restoreGState()

            // 4e. Soft overhead metallic ridge highlight along the upper spine of the stroke
            ctx.saveGState()
            ctx.beginTransparencyLayer(in: tileRect, auxiliaryInfo: nil)
            strokeM(strokeW, color: CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 1.0])!)
            ctx.setBlendMode(.sourceIn)
            ctx.translateBy(x: -0.25 * s, y: 0.95 * s)
            strokeM(strokeW * 0.34, color: CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.36])!)
            ctx.endTransparencyLayer()
            ctx.restoreGState()

            // 5. Subtle macOS glass squircle bevel rim
            let rimW = max(1.0, tileRect.width * (1.25 / 64.0))
            ctx.beginTransparencyLayer(in: tileRect, auxiliaryInfo: nil)
            ctx.addPath(bgPath)
            ctx.setLineWidth(rimW * 2.0)
            ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 1])!)
            ctx.strokePath()
            ctx.setBlendMode(.sourceIn)
            let rimCols = [
                CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.24])!,
                CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.07])!,
                CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.04])!
            ] as CFArray
            let rimGrad = CGGradient(colorsSpace: cs, colors: rimCols, locations: [0.0, 0.45, 1.0])!
            ctx.drawLinearGradient(
                rimGrad,
                start: CGPoint(x: tileRect.midX, y: tileRect.maxY),
                end: CGPoint(x: tileRect.midX, y: tileRect.minY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            ctx.endTransparencyLayer()

            ctx.restoreGState()
            return true
        }
    }
}

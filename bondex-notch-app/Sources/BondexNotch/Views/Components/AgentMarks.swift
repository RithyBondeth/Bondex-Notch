import CoreGraphics
import Foundation

/// Every agent's mark, as geometry rather than as an image asset.
///
/// The project ships no image files, and these are the reason it still does not
/// have to. A mark drawn as a path scales to any size without a set of
/// `@2x`/`@3x` exports, and is tinted by *fill* rather than by compositing —
/// which matters because these sit on a near-black panel, where anything with a
/// baked-in background shows as a pale rectangle around the glyph.
///
/// Most marks are simplified rather than traced (Codex is measured from its
/// icon, because a cloud of circles costs nothing to be exact about). At the
/// size they are actually
/// used — the orb's glyph is about 13pt across — detail below roughly half a
/// point is not resolvable, so fidelity there costs path complexity and buys
/// nothing. What has to survive simplification is the *silhouette*, because that
/// is what makes a mark recognisable at a glance over the menu bar.
///
/// Used nominatively: each identifies the product it names, which is the one
/// thing a product's mark is always allowed to do.
enum AgentMarks {

    /// Natural width ÷ height for an agent's mark, so callers can size a box for
    /// it without stretching it.
    static func aspect(for kind: AgentKind) -> CGFloat {
        if let mark = kind.pixelMark {
            return 16 / CGFloat(mark.count)
        }
        // Every drawn mark is designed in a square.
        return 1
    }

    /// Marks with interior holes — an eye, a cut-out — are built as one path with
    /// the hole wound as a second subpath, which only reads as a hole under the
    /// even-odd rule. Harmless for the marks without holes: their subpaths never
    /// overlap, so both rules agree.
    static var fillRule: CGPathFillRule { .evenOdd }

    /// The mark as a filled path, laid out in `box`.
    ///
    /// Always a *fill*, never a stroke, even for the marks that are drawn as
    /// lines: those are stroked into an outline here (`copy(strokingWithWidth:)`)
    /// so that every caller — the Core Animation layer, the SwiftUI shape, the
    /// offscreen renderer — has one thing to draw and one place to set a colour.
    static func path(for kind: AgentKind, in box: CGRect) -> CGPath {
        // A layer is laid out before it is sized, so this is asked for a zero
        // box on the way past. Every mark answers the same way — nothing to
        // draw — rather than each returning its own degenerate shape: a
        // zero-width stroke in particular is undefined rather than invisible.
        guard box.width > 0, box.height > 0 else { return CGMutablePath() }

        if let mark = kind.pixelMark {
            return AgentOrbView.path(for: mark, in: box)
        }
        switch kind {
        case .codex: return codex(in: box)
        case .antigravity: return antigravity(in: box)
        case .cursor: return cursor(in: box)
        case .gemini: return gemini(in: box)
        case .opencode: return opencode(in: box)
        default: return ollama(in: box)
        }
    }

    // MARK: - Marks
    //
    // Each is written in a unit square with y *down*, the way the artwork reads,
    // and flipped once at the end by `scaled(_:in:)` — layer geometry has its
    // origin at the bottom, and doing the flip per-point is how a mark ends up
    // silently upside down.

    /// Codex: the six-lobed cloud with the terminal prompt, `>_`, cut out of it.
    ///
    /// Measured from the Codex app icon rather than drawn by eye. The cloud is
    /// six circles of radius 0.2513 whose centres sit 0.26 from the middle, the
    /// first at 15° below the horizontal and then every 60°; that union matches
    /// the icon's outline to within 0.7px at 612px. The circles leave a pinhole
    /// at the centre, so a disc fills it. The prompt is two round-capped strokes
    /// 0.0768 wide, subtracted so it shows the panel through the cloud the way
    /// the icon shows its light glyph.
    private static func codex(in box: CGRect) -> CGPath {
        var cloud: CGPath = CGPath(ellipseIn: rect(0.2, 0.2, 0.6, 0.6, box), transform: nil)
        let radius = 0.2513
        for lobe in 0..<6 {
            let angle = (15 + Double(lobe) * 60) * .pi / 180
            let x = 0.5 + 0.26 * cos(angle), y = 0.5 + 0.26 * sin(angle)
            let circle = CGPath(
                ellipseIn: rect(x - radius, y - radius, radius * 2, radius * 2, box),
                transform: nil
            )
            cloud = cloud.union(circle)
        }

        let prompt = CGMutablePath()
        prompt.move(to: unit(0.2737, 0.3668, box))
        prompt.addLine(to: unit(0.3489, 0.5041, box))
        prompt.addLine(to: unit(0.2737, 0.6413, box))
        prompt.move(to: unit(0.5335, 0.6413, box))
        prompt.addLine(to: unit(0.7230, 0.6413, box))
        let strokes = prompt.copy(
            strokingWithWidth: box.width * 0.0768,
            lineCap: .round,
            lineJoin: .round,
            miterLimit: 10
        )

        return cloud.subtracting(strokes)
    }

    /// Antigravity: the symmetrical floating arch / A-delta silhouette from
    /// the Antigravity app icon, drawn as one smooth closed cubic spline.
    private static func antigravity(in box: CGRect) -> CGPath {
        let path = CGMutablePath()
        // Apex at top centre.
        path.move(to: unit(0.50, 0.08, box))
        // Outer right flank sweeping down to the flared right foot.
        path.addCurve(
            to: unit(0.90, 0.87, box),
            control1: unit(0.69, 0.08, box),
            control2: unit(0.76, 0.68, box)
        )
        // Rounded right foot tip.
        path.addCurve(
            to: unit(0.80, 0.91, box),
            control1: unit(0.93, 0.91, box),
            control2: unit(0.86, 0.94, box)
        )
        // Inner right arch rising to the centre hollow.
        path.addCurve(
            to: unit(0.50, 0.56, box),
            control1: unit(0.68, 0.80, box),
            control2: unit(0.62, 0.56, box)
        )
        // Inner left arch descending to the left foot.
        path.addCurve(
            to: unit(0.20, 0.91, box),
            control1: unit(0.38, 0.56, box),
            control2: unit(0.32, 0.80, box)
        )
        // Rounded left foot tip.
        path.addCurve(
            to: unit(0.10, 0.87, box),
            control1: unit(0.14, 0.94, box),
            control2: unit(0.07, 0.91, box)
        )
        // Outer left flank rising back to the apex.
        path.addCurve(
            to: unit(0.50, 0.08, box),
            control1: unit(0.24, 0.68, box),
            control2: unit(0.31, 0.08, box)
        )
        path.closeSubpath()
        return path
    }

    /// Cursor: isometric 3D hexagon cube with the signature pointer cutout.
    private static func cursor(in box: CGRect) -> CGPath {
        let path = CGMutablePath()
        // Outer hexagon.
        path.move(to: unit(0.50, 0.04, box))
        path.addLine(to: unit(0.92, 0.27, box))
        path.addLine(to: unit(0.92, 0.73, box))
        path.addLine(to: unit(0.50, 0.96, box))
        path.addLine(to: unit(0.08, 0.73, box))
        path.addLine(to: unit(0.08, 0.27, box))
        path.closeSubpath()
        // Inner right-leaning cursor wedge cutout.
        path.move(to: unit(0.16, 0.30, box))
        path.addLine(to: unit(0.84, 0.30, box))
        path.addLine(to: unit(0.50, 0.88, box))
        path.addLine(to: unit(0.50, 0.50, box))
        path.closeSubpath()
        return path
    }

    /// Gemini: four-point concave sparkle star.
    private static func gemini(in box: CGRect) -> CGPath {
        let path = CGMutablePath()
        path.move(to: unit(0.50, 0.04, box))
        path.addQuadCurve(to: unit(0.96, 0.50, box), control: unit(0.54, 0.46, box))
        path.addQuadCurve(to: unit(0.50, 0.96, box), control: unit(0.54, 0.54, box))
        path.addQuadCurve(to: unit(0.04, 0.50, box), control: unit(0.46, 0.54, box))
        path.addQuadCurve(to: unit(0.50, 0.04, box), control: unit(0.46, 0.46, box))
        path.closeSubpath()
        return path
    }

    /// opencode: sharp orthogonal 4×5 terminal-grid "O" with its lower inner
    /// counter block, measured from the official `opencode.svg` (`240×300`,
    /// 60px grid units: outer `0..4 × 0..5`, counter `1..3 × 1..4`, lower
    /// block `1..3 × 2..4`).
    ///
    /// In a single-colour monochrome path, the lower counter block is inset
    /// slightly inside the cutout so the even-odd fill rule renders both the
    /// crisp outer frame and the signature lower inner block instead of merging
    /// them into an indistinguishable rectangle.
    private static func opencode(in box: CGRect) -> CGPath {
        let path = CGMutablePath()
        // Outer 4:5 frame centred in the unit square (x: 0.10...0.90, y: 0...1).
        path.addRect(rect(0.10, 0.00, 0.80, 1.00, box))
        // Inner counter cutout (2:3, exact 1-unit border all around).
        path.addRect(rect(0.30, 0.20, 0.40, 0.60, box))
        // Lower inner block (filled back in by even-odd, inset for monochrome legibility).
        path.addRect(rect(0.36, 0.46, 0.28, 0.28, box))
        return path
    }

    /// Ollama: the llama, as a silhouette.
    ///
    /// Also the mark for any agent Bondex does not know, which is the reason it
    /// is a silhouette rather than the original outline drawing. That drawing is
    /// line art with ears, a muzzle and two eyes inside a 13pt circle; stroked at
    /// that size the lines merge into a smudge. Filled, the ears and the head
    /// still read, and the eyes survive as cut-outs.
    private static func ollama(in box: CGRect) -> CGPath {
        let path = CGMutablePath()

        // Ears: narrow, upright, rounded at the tip.
        for x in [0.24, 0.60] {
            path.addRoundedRect(
                in: rect(x, 0.04, 0.16, 0.34, box),
                cornerWidth: box.width * 0.08,
                cornerHeight: box.width * 0.08
            )
        }

        // Head and body as one rounded mass, widest at the jaw.
        path.addRoundedRect(
            in: rect(0.16, 0.26, 0.68, 0.70, box),
            cornerWidth: box.width * 0.26,
            cornerHeight: box.width * 0.24
        )

        // Eyes, punched out by the even-odd rule.
        for x in [0.30, 0.58] {
            path.addEllipse(in: rect(x, 0.46, 0.12, 0.12, box))
        }
        // Muzzle.
        path.addEllipse(in: rect(0.36, 0.64, 0.28, 0.20, box))

        return path
    }

    // MARK: - Unit helpers

    /// A point in the unit square, with y measured *down* from the top.
    private static func unit(_ x: CGFloat, _ y: CGFloat, _ box: CGRect) -> CGPoint {
        CGPoint(x: box.minX + x * box.width, y: box.minY + (1 - y) * box.height)
    }

    /// A rect in the unit square, with y measured *down* from the top.
    private static func rect(
        _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ box: CGRect
    ) -> CGRect {
        CGRect(
            x: box.minX + x * box.width,
            y: box.minY + (1 - y - height) * box.height,
            width: width * box.width,
            height: height * box.height
        )
    }
}

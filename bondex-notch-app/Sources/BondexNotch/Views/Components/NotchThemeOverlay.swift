import SwiftUI

/// Full-notch procedural artwork, surface textures, architectural frames, and
/// subtle ambient animations for all 14 curated Bondex Notch Theme Styles.
///
/// - **0% idle CPU when collapsed or peeking:** live `TimelineView` animation
///   runs ONLY while `isExpanded && isAnimated && !reduceMotion && !isRenderingOffscreen`.
/// - **Non-interactive:** always `.allowsHitTesting(false)` and `.accessibilityHidden(true)`.
/// - **Readability-first:** artwork layers softly beneath cards and along the
///   outer perimeter so every widget remains crisp and effortless to scan.
struct NotchThemeDecorationOverlay: View {
    let motif: Theme.Motif
    let primary: Color
    let secondary: Color
    let isExpanded: Bool
    let isFloating: Bool
    let flareInset: CGFloat
    let cornerRadius: CGFloat
    var isAnimated: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isRenderingOffscreen) private var isRenderingOffscreen

    private var shouldAnimate: Bool {
        isAnimated && isExpanded && !reduceMotion && !isRenderingOffscreen && motif != .none
    }

    var body: some View {
        Group {
            if motif == .none {
                EmptyView()
            } else if shouldAnimate {
                TimelineView(.periodic(from: .now, by: 1.0 / 12.0)) { timeline in
                    renderMotif(time: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                renderMotif(time: 0)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func renderMotif(time: TimeInterval) -> some View {
        switch motif {
        case .none:
            EmptyView()
        case .metallicSheen:
            titaniumMetalBackdrop(time: time)
        case .hudBrackets:
            reactorHUDBackdrop(time: time)
        case .stealthChevrons:
            shadowCarbonBackdrop(time: time)
        case .neonPulse:
            cyberNeonBackdrop(time: time)
        case .pixelArcade:
            pixelArcadeBackdrop(time: time)
        case .pixelPastel:
            pixelPastelBackdrop(time: time)
        case .pixelPocket:
            pixelPocketBackdrop(time: time)
        case .pixelKingdom:
            pixelKingdomBackdrop(time: time)
        case .starlight:
            princessRoyalBackdrop(time: time)
        case .sakuraPetals:
            sakuraDreamBackdrop(time: time)
        case .champagneGlow:
            champagneEditorialBackdrop(time: time)
        case .organicAura:
            matchaOrganicBackdrop(time: time)
        case .fireflies:
            enchantedFirefliesBackdrop(time: time)
        }
    }

    // MARK: 1. Reactor HUD — Crimson-Gold Armor Plates, Hex Nano-Mesh, Arc Reactor Core & Holographic HUD

    private func reactorHUDBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let innerW = max(size.width - x0 * 2, 1)
            let mid = size.width / 2

            // Brushed crimson-gold metallic armor sheen.
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: secondary.opacity(0.20), location: 0.0),
                        .init(color: .clear, location: 0.30),
                        .init(color: primary.opacity(0.12), location: 0.68),
                        .init(color: secondary.opacity(0.22), location: 1.0)
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: size.width, y: size.height)
                )
            )

            if isExpanded {
                let xLeft = x0 + 7
                let xRight = size.width - x0 - 7
                let yBot = size.height - 7

                // Subtle hexagonal nano-armor honeycomb mesh along left & right side margins.
                let hexR: CGFloat = 6.5
                var hexPath = Path()
                for side in [0, 1] {
                    let baseX = side == 0 ? xLeft + 4 : xRight - 22
                    var row = 0
                    var hy: CGFloat = 34
                    while hy < size.height - 20 {
                        for col in 0..<2 {
                            let cx = baseX + CGFloat(col) * hexR * 1.6 + (row.isMultiple(of: 2) ? 0 : hexR * 0.8)
                            for i in 0..<6 {
                                let a = Double(i) * .pi / 3.0
                                let pt = CGPoint(x: cx + cos(a) * hexR * 0.68, y: hy + sin(a) * hexR * 0.68)
                                if i == 0 { hexPath.move(to: pt) } else { hexPath.addLine(to: pt) }
                            }
                            hexPath.closeSubpath()
                        }
                        hy += hexR * 1.45
                        row += 1
                    }
                }
                context.stroke(hexPath, with: .color(secondary.opacity(0.15)), style: StrokeStyle(lineWidth: 0.65))

                // Sculpted crimson-gold iron-suit faceplate brow armor seams framing the upper wings.
                var armorSeams = Path()
                armorSeams.move(to: CGPoint(x: x0 + 4, y: 29))
                armorSeams.addLine(to: CGPoint(x: mid - 114, y: 29))
                armorSeams.addLine(to: CGPoint(x: mid - 96, y: 16))
                armorSeams.move(to: CGPoint(x: size.width - x0 - 4, y: 29))
                armorSeams.addLine(to: CGPoint(x: mid + 114, y: 29))
                armorSeams.addLine(to: CGPoint(x: mid + 96, y: 16))
                // Secondary gold brow pinstripe
                armorSeams.move(to: CGPoint(x: xLeft + 38, y: 6))
                armorSeams.addLine(to: CGPoint(x: mid - 108, y: 6))
                context.stroke(
                    armorSeams,
                    with: .linearGradient(
                        Gradient(colors: [secondary.opacity(0.22), secondary.opacity(0.75), secondary.opacity(0.22)]),
                        startPoint: CGPoint(x: x0, y: 22),
                        endPoint: CGPoint(x: size.width - x0, y: 22)
                    ),
                    style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round)
                )

                // High-detail miniature glowing Arc Reactor emblem in the open upper-left wing!
                let miniCore = CGPoint(x: mid - 134, y: 15)
                let corePulse = time > 0 ? (0.80 + 0.20 * sin(time * 3.0)) : 0.96
                context.fill(
                    Path(ellipseIn: CGRect(x: miniCore.x - 11, y: miniCore.y - 11, width: 22, height: 22)),
                    with: .radialGradient(
                        Gradient(colors: [primary.opacity(0.45 * corePulse), .clear]),
                        center: miniCore,
                        startRadius: 0,
                        endRadius: 11
                    )
                )
                context.stroke(
                    Path(ellipseIn: CGRect(x: miniCore.x - 7.5, y: miniCore.y - 7.5, width: 15, height: 15)),
                    with: .color(secondary.opacity(0.88)),
                    style: StrokeStyle(lineWidth: 1.2)
                )
                context.stroke(
                    Path(ellipseIn: CGRect(x: miniCore.x - 5.2, y: miniCore.y - 5.2, width: 10.4, height: 10.4)),
                    with: .color(primary.opacity(0.95)),
                    style: StrokeStyle(lineWidth: 1.1, dash: [2.2, 1.5])
                )
                // Glowing triangular inner plasma core
                var tri = Path()
                tri.move(to: CGPoint(x: miniCore.x - 3.6, y: miniCore.y - 2.2))
                tri.addLine(to: CGPoint(x: miniCore.x + 3.6, y: miniCore.y - 2.2))
                tri.addLine(to: CGPoint(x: miniCore.x, y: miniCore.y + 3.6))
                tri.closeSubpath()
                context.fill(tri, with: .color(.white.opacity(0.95)))
                context.stroke(tri, with: .color(primary), style: StrokeStyle(lineWidth: 0.9, lineJoin: .round))

                // Holographic HUD telemetry bar cluster beside the Settings gear in upper-left wing.
                let hudBars: [CGFloat] = [5, 9, 13, 8, 11, 6]
                for (idx, barH) in hudBars.enumerated() {
                    let bx = xLeft + 44 + CGFloat(idx) * 4.5
                    let activeH = time > 0 ? max(3, barH * (0.72 + 0.28 * sin(time * 2.5 + Double(idx)))) : barH
                    context.fill(
                        Path(roundedRect: CGRect(x: bx, y: 20 - activeH, width: 2.2, height: activeH), cornerRadius: 0.8),
                        with: .color(idx == 2 ? secondary.opacity(0.88) : primary.opacity(0.68))
                    )
                }

                // Upper-right micro HUD status diamond between camera bezel & right toolbar.
                let urDot = CGPoint(x: mid + 114, y: 14)
                context.stroke(
                    Path(ellipseIn: CGRect(x: urDot.x - 4, y: urDot.y - 4, width: 8, height: 8)),
                    with: .color(secondary.opacity(0.75)),
                    style: StrokeStyle(lineWidth: 0.9)
                )
                context.fill(
                    Path(ellipseIn: CGRect(x: urDot.x - 1.8, y: urDot.y - 1.8, width: 3.6, height: 3.6)),
                    with: .color(primary.opacity(0.92))
                )

                // Holographic cyan telemetry blueprint grid.
                let gridStep: CGFloat = 22
                var grid = Path()
                var gx = x0 + 12
                while gx < size.width - x0 {
                    grid.move(to: CGPoint(x: gx, y: 26))
                    grid.addLine(to: CGPoint(x: gx, y: size.height - 8))
                    gx += gridStep
                }
                var gy: CGFloat = 34
                while gy < size.height - 8 {
                    grid.move(to: CGPoint(x: x0 + 6, y: gy))
                    grid.addLine(to: CGPoint(x: size.width - x0 - 6, y: gy))
                    gy += gridStep
                }
                context.stroke(grid, with: .color(primary.opacity(0.10)), style: StrokeStyle(lineWidth: 0.6))

                // Holographic Arc Reactor concentric rings & radial turbine ticks.
                let center = CGPoint(x: mid, y: size.height * 0.56)
                let outerR = min(innerW * 0.26, size.height * 0.48)
                let midR = outerR * 0.72
                let innerR = outerR * 0.42

                context.fill(
                    Path(ellipseIn: CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2)),
                    with: .radialGradient(
                        Gradient(colors: [primary.opacity(0.18), primary.opacity(0.06), .clear]),
                        center: center,
                        startRadius: 0,
                        endRadius: outerR
                    )
                )

                var ring = context
                ring.translateBy(x: center.x, y: center.y)
                ring.rotate(by: .radians(time * 0.16))
                ring.stroke(
                    Path(ellipseIn: CGRect(x: -outerR, y: -outerR, width: outerR * 2, height: outerR * 2)),
                    with: .color(primary.opacity(0.26)),
                    style: StrokeStyle(lineWidth: 1.25, dash: [12, 7])
                )
                var ticks = Path()
                for idx in 0..<12 {
                    let a = Double(idx) / 12.0 * 2.0 * .pi
                    ticks.move(to: CGPoint(x: cos(a) * (midR + 3), y: sin(a) * (midR + 3)))
                    ticks.addLine(to: CGPoint(x: cos(a) * (outerR - 3), y: sin(a) * (outerR - 3)))
                }
                ring.stroke(ticks, with: .color(primary.opacity(0.22)), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))

                ring.rotate(by: .radians(-time * 0.30))
                ring.stroke(
                    Path(ellipseIn: CGRect(x: -midR, y: -midR, width: midR * 2, height: midR * 2)),
                    with: .color(secondary.opacity(0.30)),
                    style: StrokeStyle(lineWidth: 1.05, dash: [5, 5])
                )
                ring.stroke(
                    Path(ellipseIn: CGRect(x: -innerR, y: -innerR, width: innerR * 2, height: innerR * 2)),
                    with: .color(primary.opacity(0.24)),
                    style: StrokeStyle(lineWidth: 0.9)
                )

                // Slow holographic cyan telemetry scanline beam.
                if time > 0 {
                    let phase = (time * 0.20).truncatingRemainder(dividingBy: 1.0)
                    let scanY = 26 + (size.height - 34) * phase
                    let scanRect = CGRect(x: x0 + 6, y: scanY - 12, width: innerW - 12, height: 24)
                    context.fill(
                        Path(scanRect),
                        with: .linearGradient(
                            Gradient(colors: [.clear, primary.opacity(0.11), .clear]),
                            startPoint: CGPoint(x: scanRect.midX, y: scanRect.minY),
                            endPoint: CGPoint(x: scanRect.midX, y: scanRect.maxY)
                        )
                    )
                }

                // Brushed gold lower armor rail + glowing cyan power conduits along side margins.
                let arm: CGFloat = 18

                var goldRail = Path()
                goldRail.move(to: CGPoint(x: xLeft + arm + 6, y: size.height - 2.5))
                goldRail.addLine(to: CGPoint(x: mid - 30, y: size.height - 2.5))
                goldRail.move(to: CGPoint(x: mid + 30, y: size.height - 2.5))
                goldRail.addLine(to: CGPoint(x: xRight - arm - 6, y: size.height - 2.5))
                // Fine telemetry calibration marks + twin stabilizer fins flanking bottom core.
                for dx in stride(from: -60.0, through: 60.0, by: 10.0) where abs(dx) > 26 {
                    goldRail.move(to: CGPoint(x: mid + dx, y: size.height - 5.5))
                    goldRail.addLine(to: CGPoint(x: mid + dx, y: size.height - 2.5))
                }
                context.stroke(goldRail, with: .color(secondary.opacity(0.84)), style: StrokeStyle(lineWidth: 1.35, lineCap: .round))

                // Vertical glowing side telemetry rails with lock-on mid ticks.
                var sideRails = Path()
                let midY = size.height * 0.54
                for sx in [xLeft + 0.5, xRight - 0.5] {
                    sideRails.move(to: CGPoint(x: sx, y: 42))
                    sideRails.addLine(to: CGPoint(x: sx, y: yBot - arm - 6))
                }
                sideRails.move(to: CGPoint(x: xLeft + 0.5, y: midY))
                sideRails.addLine(to: CGPoint(x: xLeft + 5.5, y: midY))
                sideRails.move(to: CGPoint(x: xRight - 0.5, y: midY))
                sideRails.addLine(to: CGPoint(x: xRight - 5.5, y: midY))
                context.stroke(sideRails, with: .color(primary.opacity(0.42)), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))

                var brackets = Path()
                brackets.move(to: CGPoint(x: xLeft, y: yBot - arm))
                brackets.addLine(to: CGPoint(x: xLeft, y: yBot - 5))
                brackets.addLine(to: CGPoint(x: xLeft + 5, y: yBot))
                brackets.addLine(to: CGPoint(x: xLeft + arm, y: yBot))

                brackets.move(to: CGPoint(x: xRight - arm, y: yBot))
                brackets.addLine(to: CGPoint(x: xRight - 5, y: yBot))
                brackets.addLine(to: CGPoint(x: xRight, y: yBot - 5))
                brackets.addLine(to: CGPoint(x: xRight, y: yBot - arm))

                let yWing: CGFloat = isFloating ? 8 : 27
                brackets.move(to: CGPoint(x: xLeft, y: yWing + 11))
                brackets.addLine(to: CGPoint(x: xLeft, y: yWing))
                brackets.addLine(to: CGPoint(x: xLeft + 10, y: yWing))

                brackets.move(to: CGPoint(x: xRight - 10, y: yWing))
                brackets.addLine(to: CGPoint(x: xRight, y: yWing))
                brackets.addLine(to: CGPoint(x: xRight, y: yWing + 11))

                context.stroke(
                    brackets,
                    with: .color(primary.opacity(0.96)),
                    style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
                )

                // Glowing Arc Reactor thruster centerpiece + twin gold armor cheeks at bottom center.
                let pulse = time > 0 ? (0.76 + 0.24 * sin(time * 2.8)) : 0.96
                context.fill(
                    Path(ellipseIn: CGRect(x: mid - 18, y: size.height - 10, width: 36, height: 14)),
                    with: .radialGradient(
                        Gradient(colors: [primary.opacity(0.72 * pulse), .clear]),
                        center: CGPoint(x: mid, y: size.height - 3),
                        startRadius: 0,
                        endRadius: 18
                    )
                )
                for dir in [-1.0, 1.0] {
                    var fin = Path()
                    fin.move(to: CGPoint(x: mid + dir * 19, y: size.height - 2.0))
                    fin.addLine(to: CGPoint(x: mid + dir * 25, y: size.height - 5.2))
                    fin.addLine(to: CGPoint(x: mid + dir * 28, y: size.height - 2.0))
                    fin.closeSubpath()
                    context.fill(fin, with: .color(secondary.opacity(0.92)))
                }
                context.fill(
                    Path(roundedRect: CGRect(x: mid - 16, y: size.height - 4.4, width: 32, height: 3.0), cornerRadius: 1.5),
                    with: .color(primary.opacity(0.98))
                )
                context.fill(
                    Path(roundedRect: CGRect(x: mid - 7, y: size.height - 3.7, width: 14, height: 1.6), cornerRadius: 0.8),
                    with: .color(.white.opacity(0.94))
                )
            } else {
                var wingTicks = Path()
                wingTicks.move(to: CGPoint(x: x0 + 5, y: 6))
                wingTicks.addLine(to: CGPoint(x: x0 + 5, y: size.height - 6))
                wingTicks.move(to: CGPoint(x: size.width - x0 - 5, y: 6))
                wingTicks.addLine(to: CGPoint(x: size.width - x0 - 5, y: size.height - 6))
                context.stroke(wingTicks, with: .color(primary.opacity(0.82)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            }
        }
    }

    // MARK: 2. Pixel Arcade — 8-Bit CRT Scanlines, Pixel Stars, Hearts, Coins & Checkered Trim

    private func pixelArcadeBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let mid = size.width / 2
            let coral = Color(red: 1.0, green: 0.30, blue: 0.48)
            let cyan = Color(red: 0.28, green: 0.86, blue: 1.0)

            // Retro CRT horizontal micro-scanlines across the arcade viewport.
            var scanlines = Path()
            var sy: CGFloat = 2
            while sy < size.height {
                scanlines.move(to: CGPoint(x: 0, y: sy))
                scanlines.addLine(to: CGPoint(x: size.width, y: sy))
                sy += 3
            }
            context.stroke(scanlines, with: .color(Color.black.opacity(0.24)), style: StrokeStyle(lineWidth: 1.0))

            // Subtle arcade sky-glow gradients at corners.
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [primary.opacity(0.18), .clear]),
                    center: CGPoint(x: x0 + 24, y: size.height - 16),
                    startRadius: 2,
                    endRadius: 150
                )
            )
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [secondary.opacity(0.16), .clear]),
                    center: CGPoint(x: size.width - x0 - 24, y: size.height - 16),
                    startRadius: 2,
                    endRadius: 150
                )
            )

            if isExpanded {
                // Crisp 8-bit stepped inner pixel border along the lower perimeter.
                let px: CGFloat = 3
                let leftX = (x0 + 8).rounded()
                let rightX = (size.width - x0 - 8).rounded()
                let botY = (size.height - 6).rounded()

                // Stepped 8-bit checkered arcade rail centered along the bottom edge.
                let railStart = (mid - 48).rounded()
                for idx in 0..<32 {
                    let bx = railStart + CGFloat(idx) * px
                    let by = botY - (idx.isMultiple(of: 2) ? 0 : px)
                    let blockColor: Color = idx % 3 == 0 ? primary : (idx % 3 == 1 ? secondary : coral)
                    context.fill(
                        Path(CGRect(x: bx, y: by, width: px, height: px)),
                        with: .color(blockColor.opacity(0.72))
                    )
                }

                // Crisp 8-bit stepped corner brackets (mint left, coin-gold right).
                drawPixelCornerBracket(&context, x: leftX, y: botY, dirX: 1, dirY: -1, px: px, color: primary)
                drawPixelCornerBracket(&context, x: rightX, y: botY, dirX: -1, dirY: -1, px: px, color: secondary)

                // Stepped 8-bit pixel heart (upper-left wing) and pixel coin (bottom-right corner)
                // placed cleanly clear of the Home Focus chip and top buttons.
                let bob = time > 0 ? (sin(time * 3.0) > 0 ? -1.5 : 1.5) : 0.0
                drawPixelHeart(&context, origin: CGPoint(x: mid - 128, y: 8 + bob), px: 2.0, color: coral)
                drawPixelCoin(&context, origin: CGPoint(x: rightX - 24, y: botY - 16 - bob), px: 2.1, gold: secondary)

                // Twinkling 8-bit plus-sign pixel stars tucked near edges & upper wings.
                let stars: [(CGPoint, Color, Double)] = [
                    (CGPoint(x: leftX + 8, y: 34), secondary, 0.0),
                    (CGPoint(x: rightX - 14, y: 34), cyan, 1.4),
                    (CGPoint(x: leftX + 18, y: botY - 10), primary, 2.2),
                    (CGPoint(x: rightX - 42, y: botY - 10), coral, 0.9),
                    (CGPoint(x: mid + 116, y: 12), secondary, 2.9)
                ]
                for (pt, color, phase) in stars {
                    let stepBlink: Double = time > 0 ? (sin(time * 3.2 + phase) > -0.2 ? 0.92 : 0.35) : 0.9
                    drawPixelStar(&context, center: pt, px: 2.0, color: color.opacity(stepBlink))
                }
            } else {
                // Peek state: tiny crisp 8-bit stars flanking the wings.
                drawPixelStar(&context, center: CGPoint(x: x0 + 9, y: size.height - 8), px: 1.8, color: primary)
                drawPixelStar(&context, center: CGPoint(x: size.width - x0 - 9, y: size.height - 8), px: 1.8, color: secondary)
            }
        }
    }

    // MARK: 2b. Pixel Pastel — Kawaii 8-Bit Pastel Clouds, Rainbow Ribbon, Hearts & Stars

    private func pixelPastelBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let mid = size.width / 2
            let peach = Color(red: 1.00, green: 0.65, blue: 0.48)
            let lemon = Color(red: 0.99, green: 0.84, blue: 0.34)
            let sky = Color(red: 0.45, green: 0.78, blue: 1.00)
            let lavender = Color(red: 0.74, green: 0.56, blue: 0.98)

            // Soft pastel pixel dot-grid shimmer across the cotton-candy sky.
            var dotGrid = Path()
            var gy: CGFloat = 10
            while gy < size.height - 6 {
                var gx = x0 + 10
                while gx < size.width - x0 - 6 {
                    dotGrid.addRect(CGRect(x: gx, y: gy, width: 1.5, height: 1.5))
                    gx += 16
                }
                gy += 16
            }
            context.fill(dotGrid, with: .color(primary.opacity(0.08)))

            // Dreamy pastel corner glow halos.
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [primary.opacity(0.14), .clear]),
                    center: CGPoint(x: x0 + 30, y: 24),
                    startRadius: 2,
                    endRadius: 150
                )
            )
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [secondary.opacity(0.15), .clear]),
                    center: CGPoint(x: size.width - x0 - 30, y: size.height - 14),
                    startRadius: 2,
                    endRadius: 155
                )
            )

            if isExpanded {
                let px: CGFloat = 3
                let leftX = (x0 + 8).rounded()
                let rightX = (size.width - x0 - 8).rounded()
                let botY = (size.height - 6).rounded()
                let bob = time > 0 ? (sin(time * 2.4) > 0 ? -1.5 : 1.5) : 0.0

                // Fluffy 8-bit pastel pixel clouds tucked cleanly in open upper wings.
                drawPixelCloud(&context, origin: CGPoint(x: leftX + 42, y: 11 + bob * 0.5), px: 2.0)
                drawPixelCloud(&context, origin: CGPoint(x: mid + 114, y: 10 - bob * 0.5), px: 1.8)

                // Crisp 8-bit pastel rainbow ribbon centered along the bottom edge.
                let rainbowColors: [Color] = [primary, peach, lemon, secondary, sky, lavender]
                let railStart = (mid - 54).rounded()
                for idx in 0..<36 {
                    let bx = railStart + CGFloat(idx) * px
                    let by = botY - (idx.isMultiple(of: 2) ? 0 : px)
                    let c = rainbowColors[idx % rainbowColors.count]
                    context.fill(
                        Path(CGRect(x: bx, y: by, width: px, height: px)),
                        with: .color(c.opacity(0.84))
                    )
                }

                // Crisp 8-bit corner brackets (strawberry-pink left, mint-aqua right).
                drawPixelCornerBracket(&context, x: leftX, y: botY, dirX: 1, dirY: -1, px: px, color: primary)
                drawPixelCornerBracket(&context, x: rightX, y: botY, dirX: -1, dirY: -1, px: px, color: secondary)

                // Kawaii 8-bit pixel heart (upper-left wing) + 8-bit pixel diamond gem (bottom-right).
                drawPixelHeart(&context, origin: CGPoint(x: mid - 128, y: 8 + bob), px: 2.0, color: primary)
                drawPixelGem(&context, origin: CGPoint(x: rightX - 24, y: botY - 17 - bob), px: 2.0, main: secondary, highlight: .white)

                // Twinkling pastel pixel stars around the perimeter.
                let stars: [(CGPoint, Color, Double)] = [
                    (CGPoint(x: leftX + 10, y: 34), lavender, 0.0),
                    (CGPoint(x: rightX - 14, y: 34), primary, 1.3),
                    (CGPoint(x: leftX + 20, y: botY - 10), secondary, 2.1),
                    (CGPoint(x: rightX - 42, y: botY - 10), peach, 0.8)
                ]
                for (pt, color, phase) in stars {
                    let stepBlink: Double = time > 0 ? (sin(time * 2.8 + phase) > -0.2 ? 0.92 : 0.35) : 0.88
                    drawPixelStar(&context, center: pt, px: 2.0, color: color.opacity(stepBlink))
                }
            } else {
                drawPixelStar(&context, center: CGPoint(x: x0 + 9, y: size.height - 8), px: 1.8, color: primary)
                drawPixelStar(&context, center: CGPoint(x: size.width - x0 - 9, y: size.height - 8), px: 1.8, color: secondary)
            }
        }
    }

    // MARK: 2c. Pixel Pocket — Backlit Dot-Matrix Retro Handheld LCD, D-Pad, A/B & Power LED

    private func pixelPocketBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let mid = size.width / 2
            let lcdDark = Color(red: 0.09, green: 0.22, blue: 0.11)
            let lcdMid = Color(red: 0.26, green: 0.44, blue: 0.22)
            let ledRed = Color(red: 0.92, green: 0.20, blue: 0.18)

            // Authentic fine dot-matrix pixel grid across the backlit LCD viewport.
            var grid = Path()
            var gy: CGFloat = 4
            while gy < size.height {
                grid.move(to: CGPoint(x: 0, y: gy))
                grid.addLine(to: CGPoint(x: size.width, y: gy))
                gy += 4
            }
            var gx: CGFloat = 4
            while gx < size.width {
                grid.move(to: CGPoint(x: gx, y: 0))
                grid.addLine(to: CGPoint(x: gx, y: size.height))
                gx += 4
            }
            context.stroke(grid, with: .color(lcdDark.opacity(0.065)), style: StrokeStyle(lineWidth: 0.6))

            // Subtle angled vintage LCD glass reflection band.
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color.white.opacity(0.22), location: 0.0),
                        .init(color: .clear, location: 0.34),
                        .init(color: .clear, location: 0.76),
                        .init(color: lcdDark.opacity(0.08), location: 1.0)
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: size.width, y: size.height)
                )
            )

            if isExpanded {
                let px: CGFloat = 3
                let leftX = (x0 + 8).rounded()
                let rightX = (size.width - x0 - 8).rounded()
                let botY = (size.height - 6).rounded()

                // Iconic glowing red battery POWER LED on the upper-left wing.
                let ledPulse: Double = time > 0 ? (sin(time * 2.2) > -0.35 ? 1.0 : 0.68) : 0.96
                let ledOrigin = CGPoint(x: mid - 126, y: 11)
                context.fill(
                    Path(CGRect(x: ledOrigin.x - 4, y: ledOrigin.y - 4, width: 14, height: 14)),
                    with: .radialGradient(
                        Gradient(colors: [ledRed.opacity(0.42 * ledPulse), .clear]),
                        center: CGPoint(x: ledOrigin.x + 3, y: ledOrigin.y + 3),
                        startRadius: 1,
                        endRadius: 8
                    )
                )
                context.fill(
                    Path(CGRect(x: ledOrigin.x - 1, y: ledOrigin.y - 1, width: 8, height: 8)),
                    with: .color(lcdDark.opacity(0.75))
                )
                context.fill(
                    Path(CGRect(x: ledOrigin.x, y: ledOrigin.y, width: 6, height: 6)),
                    with: .color(ledRed.opacity(ledPulse))
                )
                context.fill(
                    Path(CGRect(x: ledOrigin.x + 1, y: ledOrigin.y + 1, width: 2, height: 2)),
                    with: .color(Color.white.opacity(0.82))
                )
                // Tiny 3-bar pixel battery icon beside the power LED.
                for idx in 0..<3 {
                    context.fill(
                        Path(CGRect(x: ledOrigin.x + 11 + CGFloat(idx) * 3.5, y: ledOrigin.y + 1, width: 2.2, height: 4.2)),
                        with: .color(lcdDark.opacity(0.55))
                    )
                }

                // Crisp chunky olive-ink corner brackets.
                drawPixelCornerBracket(&context, x: leftX, y: botY, dirX: 1, dirY: -1, px: px, color: primary)
                drawPixelCornerBracket(&context, x: rightX, y: botY, dirX: -1, dirY: -1, px: px, color: lcdDark)

                // Classic handheld diagonal pixel speaker grille vents centered on the bottom edge.
                for slot in 0..<5 {
                    let sx = (mid - 26 + CGFloat(slot) * 12).rounded()
                    for step in 0..<3 {
                        context.fill(
                            Path(CGRect(x: sx + CGFloat(step) * 2.2, y: botY - CGFloat(step) * 2.2, width: 2.0, height: 2.0)),
                            with: .color(lcdDark.opacity(0.45))
                        )
                    }
                }

                // Mini 8-bit pixel D-pad + angled A/B buttons tucked cleanly in the wide upper-left wing
                // so they stay crisp and unobstructed across Home, System, and Buddy tabs.
                drawPixelDPad(&context, origin: CGPoint(x: leftX + 42, y: 9), px: 1.9, color: lcdDark, highlight: lcdMid)
                let abTint = Color(red: 0.62, green: 0.14, blue: 0.32)
                for (bx, by) in [(leftX + 60, 14.0), (leftX + 67, 10.5)] {
                    context.fill(Path(CGRect(x: bx - 0.8, y: by - 0.8, width: 5.2, height: 5.2)), with: .color(lcdDark.opacity(0.55)))
                    context.fill(Path(CGRect(x: bx, y: by, width: 3.6, height: 3.6)), with: .color(abTint.opacity(0.90)))
                    context.fill(Path(CGRect(x: bx, y: by, width: 1.3, height: 1.3)), with: .color(.white.opacity(0.65)))
                }

                // Dot-matrix corner pixel accents.
                drawPixelStar(&context, center: CGPoint(x: mid + 118, y: 12), px: 1.8, color: lcdDark.opacity(0.55))
            } else {
                // Peek state: red power dot on left, olive pixel dot on right.
                context.fill(Path(CGRect(x: x0 + 8, y: size.height - 10, width: 4, height: 4)), with: .color(ledRed))
                context.fill(Path(CGRect(x: size.width - x0 - 12, y: size.height - 10, width: 4, height: 4)), with: .color(lcdDark.opacity(0.65)))
            }
        }
    }

    // MARK: 2d. Pixel Kingdom — 16-Bit RPG Quest Gold, Castle Battlements & Voxel Grass Meadow

    private func pixelKingdomBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let mid = size.width / 2
            let skyBlue = Color(red: 0.36, green: 0.78, blue: 1.00)
            let emeraldBright = Color(red: 0.36, green: 0.94, blue: 0.56)
            let emeraldDeep = Color(red: 0.14, green: 0.62, blue: 0.36)
            let voxelEarth = Color(red: 0.45, green: 0.30, blue: 0.20)
            let stoneLight = Color(red: 0.32, green: 0.42, blue: 0.68)

            // Subtle 16-bit twilight sky scan-dither bands.
            var dither = Path()
            var sy: CGFloat = 6
            while sy < size.height {
                dither.move(to: CGPoint(x: 0, y: sy))
                dither.addLine(to: CGPoint(x: size.width, y: sy))
                sy += 4
            }
            context.stroke(dither, with: .color(Color.black.opacity(0.14)), style: StrokeStyle(lineWidth: 1.0))

            // Emerald meadow glow rising from the bottom horizon + quest-gold sky shimmer.
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [secondary.opacity(0.20), .clear]),
                    center: CGPoint(x: mid, y: size.height + 10),
                    startRadius: 4,
                    endRadius: 210
                )
            )
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [primary.opacity(0.15), .clear]),
                    center: CGPoint(x: x0 + 28, y: 20),
                    startRadius: 2,
                    endRadius: 140
                )
            )

            if isExpanded {
                let px: CGFloat = 3
                let leftX = (x0 + 8).rounded()
                let rightX = (size.width - x0 - 8).rounded()
                let botY = (size.height - 6).rounded()
                let bob = time > 0 ? (sin(time * 2.6) > 0 ? -1.5 : 1.5) : 0.0

                // Subtle 16-bit castle battlement crenellations flanking the upper wings.
                for idx in 0..<5 {
                    let merlonW: CGFloat = 6
                    let step: CGFloat = 10
                    let lx = leftX + 26 + CGFloat(idx) * step
                    let rx = rightX - 32 - CGFloat(idx) * step
                    for mx in [lx, rx] {
                        if abs(mx - mid) > 102 {
                            context.fill(
                                Path(CGRect(x: mx, y: 2, width: merlonW, height: 3)),
                                with: .color(stoneLight.opacity(0.45))
                            )
                            context.fill(
                                Path(CGRect(x: mx, y: 2, width: merlonW, height: 1.2)),
                                with: .color(primary.opacity(0.45))
                            )
                        }
                    }
                }

                // Iconic 16-bit emerald grass & voxel dirt strip centered along the bottom edge!
                let grassStart = (mid - 57).rounded()
                for idx in 0..<38 {
                    let gx = grassStart + CGFloat(idx) * px
                    // Bottom voxel earth row
                    let earthColor = idx.isMultiple(of: 3) ? voxelEarth.opacity(0.85) : voxelEarth.opacity(0.68)
                    context.fill(
                        Path(CGRect(x: gx, y: botY, width: px, height: px)),
                        with: .color(earthColor)
                    )
                    // Lush stepped pixel grass overhang row
                    let grassColor = (idx % 4 == 0) ? emeraldBright : emeraldDeep
                    context.fill(
                        Path(CGRect(x: gx, y: botY - px, width: px, height: px)),
                        with: .color(grassColor.opacity(0.92))
                    )
                    // Occasional bright grass tuft / tiny pixel gold flower on top!
                    if idx % 7 == 2 {
                        context.fill(
                            Path(CGRect(x: gx, y: botY - px * 2, width: px, height: px)),
                            with: .color(emeraldBright.opacity(0.88))
                        )
                    } else if idx == 11 || idx == 27 {
                        context.fill(
                            Path(CGRect(x: gx, y: botY - px * 2, width: px, height: px)),
                            with: .color(primary.opacity(0.95))
                        )
                    }
                }

                // Crisp RPG quest-gold & emerald pixel corner brackets.
                drawPixelCornerBracket(&context, x: leftX, y: botY, dirX: 1, dirY: -1, px: px, color: primary)
                drawPixelCornerBracket(&context, x: rightX, y: botY, dirX: -1, dirY: -1, px: px, color: secondary)

                // Gleaming 16-bit cyan diamond gem (upper-left wing) + golden quest coin (bottom-right).
                drawPixelGem(&context, origin: CGPoint(x: mid - 128, y: 7 + bob), px: 2.0, main: skyBlue, highlight: .white)
                drawPixelCoin(&context, origin: CGPoint(x: rightX - 24, y: botY - 16 - bob), px: 2.1, gold: primary)

                // Twinkling RPG quest stars across the midnight castle sky.
                let stars: [(CGPoint, Color, Double)] = [
                    (CGPoint(x: leftX + 10, y: 34), primary, 0.2),
                    (CGPoint(x: rightX - 14, y: 34), skyBlue, 1.5),
                    (CGPoint(x: leftX + 18, y: botY - 10), emeraldBright, 2.4),
                    (CGPoint(x: rightX - 42, y: botY - 10), primary, 1.1),
                    (CGPoint(x: mid + 116, y: 12), primary, 2.8)
                ]
                for (pt, color, phase) in stars {
                    let stepBlink: Double = time > 0 ? (sin(time * 2.9 + phase) > -0.2 ? 0.94 : 0.35) : 0.9
                    drawPixelStar(&context, center: pt, px: 2.0, color: color.opacity(stepBlink))
                }
            } else {
                drawPixelStar(&context, center: CGPoint(x: x0 + 9, y: size.height - 8), px: 1.8, color: primary)
                drawPixelStar(&context, center: CGPoint(x: size.width - x0 - 9, y: size.height - 8), px: 1.8, color: secondary)
            }
        }
    }

    // MARK: 3. Starlight Princess — Iridescent Pearl Silk, Diamond Lace, Ornate Baroque Gold Filigree & Jeweled Tiara

    private func princessRoyalBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let mid = size.width / 2
            let waveShift = time > 0 ? sin(time * 0.85) * 18 : 0

            // Multi-pastel iridescent rainbow-pearl silk prism aurora.
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [Color.white.opacity(0.72), Color(red: 1.0, green: 0.86, blue: 0.96).opacity(0.30), .clear]),
                    center: CGPoint(x: size.width * 0.22 + waveShift, y: size.height * 0.18),
                    startRadius: 0,
                    endRadius: size.width * 0.52
                )
            )
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [Color(red: 0.82, green: 0.88, blue: 1.0).opacity(0.36), .clear]),
                    center: CGPoint(x: size.width * 0.50 - waveShift * 0.5, y: size.height * 0.25),
                    startRadius: 0,
                    endRadius: size.width * 0.44
                )
            )
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [secondary.opacity(0.30), primary.opacity(0.20), .clear]),
                    center: CGPoint(x: size.width * 0.78 - waveShift, y: size.height * 0.88),
                    startRadius: 0,
                    endRadius: size.width * 0.50
                )
            )

            // Delicate translucent pearl-lace diamond trellis woven softly into the silk.
            var trellis = Path()
            let tStep: CGFloat = 24
            var tx: CGFloat = -size.height
            while tx < size.width + size.height {
                trellis.move(to: CGPoint(x: tx, y: 0))
                trellis.addLine(to: CGPoint(x: tx + size.height, y: size.height))
                trellis.move(to: CGPoint(x: tx + size.height, y: 0))
                trellis.addLine(to: CGPoint(x: tx, y: size.height))
                tx += tStep
            }
            context.stroke(trellis, with: .color(Color.white.opacity(0.24)), style: StrokeStyle(lineWidth: 0.65))

            if isExpanded {
                let leftX = x0 + 9
                let rightX = size.width - x0 - 9
                let bottomY = size.height - 7

                // Ornate double royal gold filigree frame along bottom & sides.
                var goldFrame = Path()
                goldFrame.move(to: CGPoint(x: leftX, y: 28))
                goldFrame.addLine(to: CGPoint(x: leftX, y: bottomY - 22))
                goldFrame.addCurve(
                    to: CGPoint(x: leftX + 24, y: bottomY),
                    control1: CGPoint(x: leftX, y: bottomY - 4),
                    control2: CGPoint(x: leftX + 6, y: bottomY)
                )
                goldFrame.addLine(to: CGPoint(x: mid - 30, y: bottomY))

                goldFrame.move(to: CGPoint(x: rightX, y: 28))
                goldFrame.addLine(to: CGPoint(x: rightX, y: bottomY - 22))
                goldFrame.addCurve(
                    to: CGPoint(x: rightX - 24, y: bottomY),
                    control1: CGPoint(x: rightX, y: bottomY - 4),
                    control2: CGPoint(x: rightX - 6, y: bottomY)
                )
                goldFrame.addLine(to: CGPoint(x: mid + 30, y: bottomY))

                context.stroke(
                    goldFrame,
                    with: .linearGradient(
                        Gradient(colors: [secondary.opacity(0.40), secondary.opacity(0.95), secondary.opacity(0.40)]),
                        startPoint: CGPoint(x: leftX, y: 28),
                        endPoint: CGPoint(x: rightX, y: bottomY)
                    ),
                    style: StrokeStyle(lineWidth: 1.45, lineCap: .round)
                )

                // Graceful golden filigree ribbon & sparkling wand-star nestled in the upper-left open wing!
                var wingRibbon = Path()
                wingRibbon.move(to: CGPoint(x: leftX + 38, y: 15))
                wingRibbon.addCurve(
                    to: CGPoint(x: mid - 144, y: 15),
                    control1: CGPoint(x: leftX + 56, y: 7),
                    control2: CGPoint(x: mid - 160, y: 23)
                )
                context.stroke(wingRibbon, with: .color(secondary.opacity(0.65)), style: StrokeStyle(lineWidth: 1.05, lineCap: .round))
                let wandStar = CGPoint(x: mid - 130, y: 14)
                context.fill(
                    Path(ellipseIn: CGRect(x: wandStar.x - 10, y: wandStar.y - 10, width: 20, height: 20)),
                    with: .radialGradient(
                        Gradient(colors: [Color(red: 1.0, green: 0.94, blue: 0.56).opacity(0.55), .clear]),
                        center: wandStar,
                        startRadius: 0,
                        endRadius: 10
                    )
                )
                context.fill(Self.fourPointStar(center: wandStar, radius: 7.2), with: .color(secondary.opacity(0.96)))
                context.fill(Self.fourPointStar(center: wandStar, radius: 3.6), with: .color(.white.opacity(0.96)))
                drawMiniHeart(&context, center: CGPoint(x: mid - 116, y: 17), size: 2.5, color: primary.opacity(0.82))

                // Symmetrical baroque gold vine curls + luminous pearl teardrops tucked into both lower corners.
                for (cornerX, dir) in [(leftX + 5, 1.0), (rightX - 5, -1.0)] {
                    var curl = Path()
                    curl.move(to: CGPoint(x: cornerX, y: bottomY - 19))
                    curl.addCurve(
                        to: CGPoint(x: cornerX + dir * 19, y: bottomY - 3),
                        control1: CGPoint(x: cornerX + dir * 1, y: bottomY - 6),
                        control2: CGPoint(x: cornerX + dir * 7, y: bottomY - 3)
                    )
                    curl.addQuadCurve(
                        to: CGPoint(x: cornerX + dir * 12, y: bottomY - 10),
                        control: CGPoint(x: cornerX + dir * 19, y: bottomY - 10)
                    )
                    context.stroke(
                        curl,
                        with: .color(secondary.opacity(0.85)),
                        style: StrokeStyle(lineWidth: 1.2, lineCap: .round)
                    )
                    // Twin pearl beads nestled along the baroque curl
                    for (dx, dy) in [(dir * 4.5, -12.0), (dir * 11.0, -5.0)] {
                        context.fill(
                            Path(ellipseIn: CGRect(x: cornerX + dx - 1.4, y: bottomY + dy - 1.4, width: 2.8, height: 2.8)),
                            with: .color(.white.opacity(0.95))
                        )
                    }
                }

                // Flanking ornate golden scrollwork wings embracing the royal tiara centerpiece.
                for dir in [-1.0, 1.0] {
                    var scroll = Path()
                    scroll.move(to: CGPoint(x: mid + dir * 13, y: bottomY))
                    scroll.addQuadCurve(
                        to: CGPoint(x: mid + dir * 28, y: bottomY - 4.2),
                        control: CGPoint(x: mid + dir * 20, y: bottomY + 1.5)
                    )
                    scroll.addQuadCurve(
                        to: CGPoint(x: mid + dir * 23, y: bottomY - 7.5),
                        control: CGPoint(x: mid + dir * 30, y: bottomY - 7.5)
                    )
                    context.stroke(scroll, with: .color(secondary.opacity(0.86)), style: StrokeStyle(lineWidth: 1.05, lineCap: .round))
                }

                // Jeweled royal golden tiara crest with ruby center, amethyst side gems & 5 pearl finials.
                var crown = Path()
                crown.move(to: CGPoint(x: mid - 11.5, y: bottomY + 1.8))
                crown.addLine(to: CGPoint(x: mid - 9.2, y: bottomY - 4.8))
                crown.addLine(to: CGPoint(x: mid - 4.2, y: bottomY - 0.8))
                crown.addLine(to: CGPoint(x: mid, y: bottomY - 8.2))
                crown.addLine(to: CGPoint(x: mid + 4.2, y: bottomY - 0.8))
                crown.addLine(to: CGPoint(x: mid + 9.2, y: bottomY - 4.8))
                crown.addLine(to: CGPoint(x: mid + 11.5, y: bottomY + 1.8))
                crown.closeSubpath()
                context.fill(
                    crown,
                    with: .linearGradient(
                        Gradient(colors: [Color(red: 1.0, green: 0.96, blue: 0.62), secondary]),
                        startPoint: CGPoint(x: mid, y: bottomY - 8.2),
                        endPoint: CGPoint(x: mid, y: bottomY + 1.8)
                    )
                )
                context.stroke(crown, with: .color(.white.opacity(0.82)), style: StrokeStyle(lineWidth: 0.65))
                // Ruby center gem + twin lavender-sapphire side gems + white pearl crown finials.
                context.fill(Path(ellipseIn: CGRect(x: mid - 1.9, y: bottomY - 2.6, width: 3.8, height: 3.8)), with: .color(primary))
                context.fill(Path(ellipseIn: CGRect(x: mid - 6.8, y: bottomY - 1.6, width: 2.3, height: 2.3)), with: .color(Color(red: 0.58, green: 0.42, blue: 0.96)))
                context.fill(Path(ellipseIn: CGRect(x: mid + 4.5, y: bottomY - 1.6, width: 2.3, height: 2.3)), with: .color(Color(red: 0.58, green: 0.42, blue: 0.96)))
                for pearl in [
                    CGPoint(x: mid, y: bottomY - 8.5),
                    CGPoint(x: mid - 9.2, y: bottomY - 5.1),
                    CGPoint(x: mid + 9.2, y: bottomY - 5.1),
                    CGPoint(x: mid - 4.2, y: bottomY - 1.5),
                    CGPoint(x: mid + 4.2, y: bottomY - 1.5)
                ] {
                    context.fill(Path(ellipseIn: CGRect(x: pearl.x - 1.05, y: pearl.y - 1.05, width: 2.1, height: 2.1)), with: .color(.white))
                }

                // Twinkling multi-size 4-point diamond starlight constellations with soft fairy halos.
                let stars: [(CGPoint, CGFloat, Double, Color)] = [
                    (CGPoint(x: leftX + 16, y: bottomY - 12), 7.6, 0.0, secondary),
                    (CGPoint(x: leftX + 34, y: bottomY - 19), 4.2, 1.3, primary),
                    (CGPoint(x: leftX + 8, y: 36), 4.8, 2.2, .white),
                    (CGPoint(x: rightX - 16, y: bottomY - 12), 7.6, 0.7, secondary),
                    (CGPoint(x: rightX - 34, y: bottomY - 19), 4.2, 2.0, primary),
                    (CGPoint(x: rightX - 8, y: 36), 5.0, 3.1, secondary),
                    (CGPoint(x: mid + 115, y: 12), 5.2, 2.8, secondary),
                    (CGPoint(x: mid - 42, y: bottomY - 2), 3.4, 0.4, primary),
                    (CGPoint(x: mid + 42, y: bottomY - 2), 3.4, 1.9, primary)
                ]
                for (pt, radius, phase, color) in stars {
                    let twinkle = time > 0 ? (0.62 + 0.38 * sin(time * 2.4 + phase)) : 0.95
                    context.fill(
                        Self.fourPointStar(center: pt, radius: radius * twinkle),
                        with: .color(color.opacity(0.94 * twinkle))
                    )
                    if radius >= 5 {
                        context.fill(
                            Self.fourPointStar(center: pt, radius: radius * 0.45 * twinkle),
                            with: .color(.white.opacity(0.92 * twinkle))
                        )
                    }
                }

                // Tiny floating rose-gold hearts nestled gracefully beside the filigree wings.
                drawMiniHeart(&context, center: CGPoint(x: mid - 33, y: bottomY - 2.0), size: 2.7, color: primary.opacity(0.82))
                drawMiniHeart(&context, center: CGPoint(x: mid + 33, y: bottomY - 2.0), size: 2.7, color: primary.opacity(0.82))
            } else {
                let s1 = CGPoint(x: x0 + 9, y: size.height - 8)
                let s2 = CGPoint(x: size.width - x0 - 9, y: size.height - 8)
                context.fill(Self.fourPointStar(center: s1, radius: 4.0), with: .color(secondary.opacity(0.95)))
                context.fill(Self.fourPointStar(center: s2, radius: 4.0), with: .color(secondary.opacity(0.95)))
            }
        }
    }

    // MARK: 4. Sakura Dream — Lush Kyoto Blossom Boughs, Silk Ribbon Charm, Pastel Clouds & Drifting Petals

    private func sakuraDreamBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let mid = size.width / 2
            let leafMint = Color(red: 0.42, green: 0.74, blue: 0.54)
            let goldPollen = Color(red: 1.00, green: 0.84, blue: 0.36)

            // Dreamy dawn-sky peach-cream & sakura-rose clouds.
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [Color.white.opacity(0.78), Color(red: 1.0, green: 0.92, blue: 0.94).opacity(0.28), .clear]),
                    center: CGPoint(x: size.width * 0.20, y: size.height * 0.14),
                    startRadius: 0,
                    endRadius: size.width * 0.52
                )
            )
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .radialGradient(
                    Gradient(colors: [secondary.opacity(0.38), .clear]),
                    center: CGPoint(x: size.width * 0.80, y: size.height * 0.90),
                    startRadius: 0,
                    endRadius: size.width * 0.52
                )
            )

            if isExpanded {
                // Multi-layered fluffy pastel spring clouds along the bottom horizon.
                let cloudSpots: [(CGFloat, CGFloat, CGFloat)] = [
                    (x0 + 46, size.height + 5, 44),
                    (x0 + 110, size.height + 10, 38),
                    (size.width * 0.5, size.height + 11, 56),
                    (size.width - x0 - 108, size.height + 9, 40),
                    (size.width - x0 - 44, size.height + 5, 46)
                ]
                for (cx, cy, r) in cloudSpots {
                    context.fill(
                        Path(ellipseIn: CGRect(x: cx - r, y: cy - r * 0.62, width: r * 2, height: r * 1.24)),
                        with: .color(Color.white.opacity(0.50))
                    )
                }

                // Lush cocoa-bark Kyoto sakura branches arching across open upper-left wing & outer side borders.
                let branchColor = Color(red: 0.44, green: 0.21, blue: 0.26).opacity(0.48)
                var boughs = Path()
                boughs.move(to: CGPoint(x: x0 + 42, y: 2))
                boughs.addCurve(
                    to: CGPoint(x: mid - 106, y: 22),
                    control1: CGPoint(x: x0 + 82, y: 18),
                    control2: CGPoint(x: mid - 138, y: 6)
                )
                boughs.move(to: CGPoint(x: mid - 142, y: 12))
                boughs.addQuadCurve(to: CGPoint(x: mid - 118, y: 6), control: CGPoint(x: mid - 130, y: 8))
                // Graceful side-margin twigs sweeping in below the top buttons
                boughs.move(to: CGPoint(x: x0 - 3, y: 58))
                boughs.addQuadCurve(to: CGPoint(x: x0 + 24, y: 36), control: CGPoint(x: x0 + 8, y: 42))
                boughs.move(to: CGPoint(x: size.width - x0 + 3, y: 58))
                boughs.addQuadCurve(to: CGPoint(x: size.width - x0 - 24, y: 36), control: CGPoint(x: size.width - x0 - 8, y: 42))
                context.stroke(boughs, with: .color(branchColor), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))

                // Delicate spring mint-green leaf sprouts tucked alongside the blossoms.
                for (lx, ly, rot) in [
                    (x0 + 68, CGFloat(14), -0.5),
                    (mid - 136, CGFloat(18), 0.4),
                    (x0 + 32, size.height - 19, -0.6),
                    (size.width - x0 - 32, size.height - 19, 0.6)
                ] {
                    var lc = context
                    lc.translateBy(x: lx, y: ly)
                    lc.rotate(by: .radians(rot))
                    var leaf = Path()
                    leaf.move(to: .zero)
                    leaf.addQuadCurve(to: CGPoint(x: 9, y: 0), control: CGPoint(x: 4.5, y: -3.4))
                    leaf.addQuadCurve(to: .zero, control: CGPoint(x: 4.5, y: 3.4))
                    lc.fill(leaf, with: .color(leafMint.opacity(0.68)))
                }

                // Clustered blossoms & tiny pink buds perched cleanly along the upper & side boughs.
                let branchBlooms: [(CGPoint, CGFloat)] = [
                    (CGPoint(x: x0 + 60, y: 12), 6.2),
                    (CGPoint(x: mid - 144, y: 13), 6.8),
                    (CGPoint(x: mid - 122, y: 19), 5.0),
                    (CGPoint(x: mid - 116, y: 8), 3.8),
                    (CGPoint(x: x0 + 12, y: 43), 5.4),
                    (CGPoint(x: size.width - x0 - 12, y: 43), 5.4),
                    (CGPoint(x: mid + 115, y: 13), 5.2)
                ]
                for (pt, r) in branchBlooms {
                    drawSakuraFlower(&context, at: pt, radius: r, primary: primary, secondary: secondary)
                }

                // Multi-depth drifting notched cherry-blossom petals & golden spring sparkle dust.
                let seeds: [(Double, Double, CGFloat, Double, Double)] = [
                    (0.08, 0.28, 6.8, -0.4, 0.68),
                    (0.22, 0.80, 5.4, 0.5, 0.58),
                    (0.36, 0.16, 5.0, -0.8, 0.48),
                    (0.50, 0.90, 5.8, 0.2, 0.62),
                    (0.66, 0.84, 6.2, 0.3, 0.62),
                    (0.78, 0.26, 6.4, -0.3, 0.64),
                    (0.91, 0.72, 6.0, 0.6, 0.66),
                    (0.14, 0.90, 7.2, -0.5, 0.74),
                    (0.86, 0.91, 7.0, 0.4, 0.74)
                ]
                for (index, seed) in seeds.enumerated() {
                    let driftX = time > 0 ? sin(time * 0.75 + Double(index)) * 14 : 0
                    let driftY = time > 0
                        ? ((time * 9.0 + Double(index) * 29).truncatingRemainder(dividingBy: Double(size.height + 24)) - 12)
                        : size.height * seed.1
                    let cx = x0 + (size.width - x0 * 2) * seed.0 + driftX
                    let cy = time > 0 ? driftY : size.height * seed.1
                    let rot = seed.3 + (time > 0 ? sin(time * 1.1 + Double(index)) * 0.5 : 0)

                    var pc = context
                    pc.translateBy(x: cx, y: cy)
                    pc.rotate(by: .radians(rot))
                    pc.fill(
                        Self.sakuraPetal(size: seed.2),
                        with: .linearGradient(
                            Gradient(colors: [Color.white.opacity(0.96), secondary.opacity(seed.4 + 0.22)]),
                            startPoint: CGPoint(x: 0, y: -seed.2),
                            endPoint: CGPoint(x: 0, y: seed.2)
                        )
                    )
                }

                // Golden fairy pollen glints nestled among the blossoms.
                for (px, py, r) in [
                    (x0 + 82, CGFloat(18), CGFloat(2.2)),
                    (mid - 160, CGFloat(17), CGFloat(2.0)),
                    (mid - 20, size.height - 9, CGFloat(2.2)),
                    (mid + 20, size.height - 9, CGFloat(2.2)),
                    (size.width - x0 - 46, size.height - 14, CGFloat(2.4))
                ] {
                    context.fill(Self.fourPointStar(center: CGPoint(x: px, y: py), radius: r), with: .color(goldPollen.opacity(0.88)))
                }

                // Lush triple-blossom Kyoto bouquets framing both bottom corners + centered blossom crest!
                drawSakuraFlower(&context, at: CGPoint(x: x0 + 19, y: size.height - 17), radius: 11.2, primary: primary, secondary: secondary)
                drawSakuraFlower(&context, at: CGPoint(x: x0 + 34, y: size.height - 9), radius: 6.8, primary: primary, secondary: secondary)
                drawSakuraFlower(&context, at: CGPoint(x: x0 + 11, y: size.height - 6), radius: 5.2, primary: primary, secondary: secondary)

                drawSakuraFlower(&context, at: CGPoint(x: size.width - x0 - 19, y: size.height - 17), radius: 11.2, primary: primary, secondary: secondary)
                drawSakuraFlower(&context, at: CGPoint(x: size.width - x0 - 34, y: size.height - 9), radius: 6.8, primary: primary, secondary: secondary)
                drawSakuraFlower(&context, at: CGPoint(x: size.width - x0 - 11, y: size.height - 6), radius: 5.2, primary: primary, secondary: secondary)

                // Centered miniature blossom emblem resting on the pastel cloud ridge.
                drawSakuraFlower(&context, at: CGPoint(x: mid, y: size.height - 8), radius: 6.2, primary: primary, secondary: secondary)
            } else {
                drawSakuraFlower(&context, at: CGPoint(x: x0 + 9, y: size.height - 8), radius: 5.0, primary: primary, secondary: secondary)
                drawSakuraFlower(&context, at: CGPoint(x: size.width - x0 - 9, y: size.height - 8), radius: 5.0, primary: primary, secondary: secondary)
            }
        }
    }

    // MARK: 5. Cyber Neon — Synthwave Sunset Orb, Neon City Skyline, PCB Circuit Traces & Equalizer

    private func cyberNeonBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let innerW = max(size.width - x0 * 2, 1)
            let mid = size.width / 2
            let sunGold = Color(red: 1.00, green: 0.84, blue: 0.28)

            // Split electric cyan (left) & hot magenta (right) ambient neon edge bloom.
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: primary.opacity(0.32), location: 0.0),
                        .init(color: .clear, location: 0.34),
                        .init(color: .clear, location: 0.66),
                        .init(color: secondary.opacity(0.32), location: 1.0)
                    ]),
                    startPoint: CGPoint(x: 0, y: size.height / 2),
                    endPoint: CGPoint(x: size.width, y: size.height / 2)
                )
            )

            if isExpanded {
                let leftX = x0 + 6
                let rightX = size.width - x0 - 6
                let yBot = size.height - 3

                // Miniature sliced glowing synthwave sun + neon chevron badge in the open upper-left wing!
                let miniSun = CGPoint(x: mid - 132, y: 15)
                let miniSunRect = CGRect(x: miniSun.x - 8, y: miniSun.y - 8, width: 16, height: 16)
                context.fill(
                    Path(ellipseIn: miniSunRect.insetBy(dx: -4, dy: -4)),
                    with: .radialGradient(
                        Gradient(colors: [secondary.opacity(0.45), .clear]),
                        center: miniSun,
                        startRadius: 2,
                        endRadius: 12
                    )
                )
                var miniSunClip = context
                miniSunClip.clip(to: Path(ellipseIn: miniSunRect))
                miniSunClip.fill(
                    Path(miniSunRect),
                    with: .linearGradient(
                        Gradient(colors: [sunGold, Color(red: 1.0, green: 0.35, blue: 0.55), secondary]),
                        startPoint: CGPoint(x: miniSun.x, y: miniSunRect.minY),
                        endPoint: CGPoint(x: miniSun.x, y: miniSunRect.maxY)
                    )
                )
                for slice in 0..<3 {
                    let sy = miniSun.y + CGFloat(slice) * 2.6 + 0.5
                    miniSunClip.fill(
                        Path(CGRect(x: miniSunRect.minX, y: sy, width: miniSunRect.width, height: 1.1)),
                        with: .color(Color(red: 0.11, green: 0.04, blue: 0.27))
                    )
                }

                // Cyber double-chevron pulse dashes + neon micro-equalizer bars tucked cleanly in the
                // open upper-left wing so they stay unobstructed across every tab!
                for idx in 0..<3 {
                    let cx = leftX + 42 + CGFloat(idx) * 7.5
                    var chev = Path()
                    chev.move(to: CGPoint(x: cx, y: 10))
                    chev.addLine(to: CGPoint(x: cx + 4.0, y: 14.5))
                    chev.addLine(to: CGPoint(x: cx, y: 19))
                    context.stroke(
                        chev,
                        with: .color((idx == 2 ? secondary : primary).opacity(0.84 - Double(idx) * 0.14)),
                        style: StrokeStyle(lineWidth: 1.45, lineCap: .round, lineJoin: .round)
                    )
                }
                let eqHeights: [CGFloat] = [5, 10, 7, 12, 8, 4]
                for (idx, h) in eqHeights.enumerated() {
                    let bx = leftX + 74 + CGFloat(idx) * 4.0
                    let dynamicH = time > 0 ? max(3, h * (0.62 + 0.38 * sin(time * 4.2 + Double(idx) * 1.1))) : h
                    let barColor = idx < 3 ? primary : secondary
                    context.fill(
                        Path(roundedRect: CGRect(x: bx, y: 20 - dynamicH, width: 2.3, height: dynamicH), cornerRadius: 0.8),
                        with: .color(barColor.opacity(0.88))
                    )
                }

                // Upper-right neon plasma lightning spark between camera bezel & toolbar.
                var bolt = Path()
                bolt.move(to: CGPoint(x: mid + 116, y: 8))
                bolt.addLine(to: CGPoint(x: mid + 111.5, y: 14.5))
                bolt.addLine(to: CGPoint(x: mid + 115, y: 14.5))
                bolt.addLine(to: CGPoint(x: mid + 111, y: 21))
                context.stroke(bolt, with: .color(primary.opacity(0.95)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))

                // Retro sliced synthwave sunset orb glowing softly behind the horizon grid.
                let horizonY = size.height * 0.48
                let sunR = min(innerW * 0.16, size.height * 0.32)
                let sunCenter = CGPoint(x: mid, y: horizonY)
                let sunRect = CGRect(x: sunCenter.x - sunR, y: sunCenter.y - sunR, width: sunR * 2, height: sunR * 2)
                var sunClip = context
                sunClip.clip(to: Path(ellipseIn: sunRect))
                sunClip.fill(
                    Path(sunRect),
                    with: .linearGradient(
                        Gradient(colors: [
                            sunGold.opacity(0.28),
                            Color(red: 1.0, green: 0.32, blue: 0.52).opacity(0.26),
                            secondary.opacity(0.22)
                        ]),
                        startPoint: CGPoint(x: mid, y: sunRect.minY),
                        endPoint: CGPoint(x: mid, y: sunRect.maxY)
                    )
                )
                for slice in 0..<4 {
                    let sy = horizonY + CGFloat(slice) * 4.5 - 4
                    sunClip.fill(
                        Path(CGRect(x: sunRect.minX, y: sy, width: sunRect.width, height: 1.8)),
                        with: .color(Color(red: 0.08, green: 0.03, blue: 0.21).opacity(0.75))
                    )
                }

                // Glowing perspective synthwave neon laser grid.
                let vanish = CGPoint(x: mid, y: horizonY - 24)
                var rays = Path()
                for step in -7...7 {
                    let bx = mid + CGFloat(step) * (innerW * 0.11)
                    rays.move(to: CGPoint(x: vanish.x + (bx - vanish.x) * 0.30, y: horizonY))
                    rays.addLine(to: CGPoint(x: bx, y: size.height))
                }
                context.stroke(
                    rays,
                    with: .linearGradient(
                        Gradient(colors: [.clear, secondary.opacity(0.32), primary.opacity(0.46)]),
                        startPoint: CGPoint(x: mid, y: horizonY),
                        endPoint: CGPoint(x: mid, y: size.height)
                    ),
                    style: StrokeStyle(lineWidth: 0.95)
                )

                let scrollPhase = time > 0 ? (time * 0.36).truncatingRemainder(dividingBy: 1.0) : 0.28
                for row in 0..<6 {
                    let t = (Double(row) + scrollPhase) / 6.0
                    let eased = t * t
                    let y = horizonY + (size.height - horizonY) * eased
                    var line = Path()
                    line.move(to: CGPoint(x: x0 + 4, y: y))
                    line.addLine(to: CGPoint(x: size.width - x0 - 4, y: y))
                    context.stroke(
                        line,
                        with: .linearGradient(
                            Gradient(colors: [primary.opacity(0.38 * eased), secondary.opacity(0.38 * eased)]),
                            startPoint: CGPoint(x: x0, y: y),
                            endPoint: CGPoint(x: size.width - x0, y: y)
                        ),
                        style: StrokeStyle(lineWidth: 0.9)
                    )
                }

                // Multi-branch glowing PCB circuit traces running cleanly down left (cyan) & right (magenta) margins.
                var leftTrace = Path()
                leftTrace.move(to: CGPoint(x: leftX, y: 30))
                leftTrace.addLine(to: CGPoint(x: leftX, y: size.height * 0.56))
                leftTrace.addLine(to: CGPoint(x: leftX + 5, y: size.height * 0.56 + 5))
                leftTrace.addLine(to: CGPoint(x: leftX + 5, y: size.height - 14))
                leftTrace.move(to: CGPoint(x: leftX, y: 48))
                leftTrace.addLine(to: CGPoint(x: leftX + 4, y: 52))
                leftTrace.addLine(to: CGPoint(x: leftX + 4, y: 68))
                context.stroke(leftTrace, with: .color(primary.opacity(0.84)), style: StrokeStyle(lineWidth: 1.25))
                context.fill(Path(ellipseIn: CGRect(x: leftX + 2.5, y: size.height - 16.5, width: 5, height: 5)), with: .color(primary))
                context.fill(Path(ellipseIn: CGRect(x: leftX + 2.2, y: 67, width: 3.6, height: 3.6)), with: .color(.white.opacity(0.9)))

                var rightTrace = Path()
                rightTrace.move(to: CGPoint(x: rightX, y: 30))
                rightTrace.addLine(to: CGPoint(x: rightX, y: size.height * 0.56))
                rightTrace.addLine(to: CGPoint(x: rightX - 5, y: size.height * 0.56 + 5))
                rightTrace.addLine(to: CGPoint(x: rightX - 5, y: size.height - 14))
                rightTrace.move(to: CGPoint(x: rightX, y: 48))
                rightTrace.addLine(to: CGPoint(x: rightX - 4, y: 52))
                rightTrace.addLine(to: CGPoint(x: rightX - 4, y: 68))
                context.stroke(rightTrace, with: .color(secondary.opacity(0.84)), style: StrokeStyle(lineWidth: 1.25))
                context.fill(Path(ellipseIn: CGRect(x: rightX - 7.5, y: size.height - 16.5, width: 5, height: 5)), with: .color(secondary))
                context.fill(Path(ellipseIn: CGRect(x: rightX - 5.8, y: 67, width: 3.6, height: 3.6)), with: .color(.white.opacity(0.9)))

                // Layered glowing dual neon tube rails with white-hot plasma core & diamond spark at bottom center.
                var leftTube = Path()
                leftTube.move(to: CGPoint(x: x0 + 10, y: yBot))
                leftTube.addLine(to: CGPoint(x: mid - 6, y: yBot))
                context.stroke(leftTube, with: .color(primary.opacity(0.50)), style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                context.stroke(leftTube, with: .color(primary), style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
                context.stroke(leftTube, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 0.75, lineCap: .round))

                var rightTube = Path()
                rightTube.move(to: CGPoint(x: mid + 6, y: yBot))
                rightTube.addLine(to: CGPoint(x: size.width - x0 - 10, y: yBot))
                context.stroke(rightTube, with: .color(secondary.opacity(0.50)), style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                context.stroke(rightTube, with: .color(secondary), style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
                context.stroke(rightTube, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 0.75, lineCap: .round))

                context.fill(Self.fourPointStar(center: CGPoint(x: mid, y: yBot), radius: 5.2), with: .color(.white))
            }
        }
    }

    // MARK: 6. Shadow Knight — 3D Carbon-Fiber Twill, Faceted Stealth Armor & Glowing Signal-Amber Crest

    private func shadowCarbonBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let mid = size.width / 2

            // Realistic deep 3D diagonal twill carbon-fiber weave pattern across entire panel.
            let step: CGFloat = 6.5
            var weaveLight = Path()
            var weaveDark = Path()
            var offset: CGFloat = -size.height
            var toggle = false
            while offset < size.width + size.height {
                let p1 = CGPoint(x: offset, y: 0)
                let p2 = CGPoint(x: offset + size.height, y: size.height)
                if toggle {
                    weaveLight.move(to: p1)
                    weaveLight.addLine(to: p2)
                } else {
                    weaveDark.move(to: p1)
                    weaveDark.addLine(to: p2)
                }
                toggle.toggle()
                offset += step
            }
            context.stroke(weaveLight, with: .color(Color.white.opacity(0.08)), style: StrokeStyle(lineWidth: 2.8, dash: [5, 5]))
            context.stroke(weaveDark, with: .color(Color.black.opacity(0.46)), style: StrokeStyle(lineWidth: 2.5, dash: [5, 5], dashPhase: 5))

            // Directional brushed gunmetal sheen + subtle sweeping spotlight shimmer.
            let sheenShift = time > 0 ? sin(time * 0.6) * 0.08 : 0
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: secondary.opacity(0.18), location: 0),
                        .init(color: .clear, location: 0.36 + sheenShift),
                        .init(color: primary.opacity(0.11), location: 1)
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: size.width, y: size.height)
                )
            )

            if isExpanded {
                let xInset = x0 + 8
                let xRight = size.width - x0 - 8
                let yBot = size.height - 7
                let len: CGFloat = 15

                // Angular stealth-fighter faceted armor panel lines across upper wings.
                var stealthSeams = Path()
                stealthSeams.move(to: CGPoint(x: x0 + 4, y: 28))
                stealthSeams.addLine(to: CGPoint(x: mid - 116, y: 28))
                stealthSeams.addLine(to: CGPoint(x: mid - 98, y: 12))
                stealthSeams.move(to: CGPoint(x: size.width - x0 - 4, y: 28))
                stealthSeams.addLine(to: CGPoint(x: mid + 116, y: 28))
                stealthSeams.addLine(to: CGPoint(x: mid + 98, y: 12))
                context.stroke(stealthSeams, with: .color(secondary.opacity(0.46)), style: StrokeStyle(lineWidth: 1.0, lineJoin: .miter))

                // Iconic glowing signal-amber Dark-Knight Wing Crest emblem in the open upper-left wing!
                let wingOrigin = CGPoint(x: mid - 134, y: 15)
                context.fill(
                    Path(ellipseIn: CGRect(x: wingOrigin.x - 14, y: wingOrigin.y - 8, width: 28, height: 16)),
                    with: .radialGradient(
                        Gradient(colors: [primary.opacity(0.32), .clear]),
                        center: wingOrigin,
                        startRadius: 1,
                        endRadius: 14
                    )
                )
                drawKnightWingCrest(&context, center: wingOrigin, width: 24, height: 9.5, color: primary.opacity(0.95))

                // Tactical stealth radar range-scale ticks beside the Settings gear in upper-left wing.
                var radarScale = Path()
                for idx in 0..<7 {
                    let rx = xInset + 40 + CGFloat(idx) * 5.2
                    let h: CGFloat = idx == 3 ? 7.0 : (idx.isMultiple(of: 2) ? 4.5 : 2.8)
                    radarScale.move(to: CGPoint(x: rx, y: 18))
                    radarScale.addLine(to: CGPoint(x: rx, y: 18 - h))
                }
                context.stroke(radarScale, with: .color(secondary.opacity(0.68)), style: StrokeStyle(lineWidth: 1.0, lineCap: .square))
                context.fill(Path(CGRect(x: xInset + 54.5, y: 9, width: 2.6, height: 2.6)), with: .color(primary.opacity(0.92)))

                // Twin amber micro-status LEDs in upper-right open wing.
                for idx in 0..<2 {
                    context.fill(
                        Path(roundedRect: CGRect(x: mid + 111 + CGFloat(idx) * 5.5, y: 13.5, width: 3.2, height: 3.2), cornerRadius: 0.6),
                        with: .color(idx == 0 ? primary.opacity(0.95) : secondary.opacity(0.65))
                    )
                }

                // Vertical tactical rangefinder notches etched along both outer side pillars.
                var sideTicks = Path()
                var ty: CGFloat = 46
                while ty < yBot - 24 {
                    sideTicks.move(to: CGPoint(x: xInset - 2, y: ty))
                    sideTicks.addLine(to: CGPoint(x: xInset + 1.5, y: ty))
                    sideTicks.move(to: CGPoint(x: xRight + 2, y: ty))
                    sideTicks.addLine(to: CGPoint(x: xRight - 1.5, y: ty))
                    ty += 14
                }
                context.stroke(sideTicks, with: .color(secondary.opacity(0.45)), style: StrokeStyle(lineWidth: 0.9))

                // Sculpted gunmetal armor corner chevrons & tactical bottom calibration scales.
                var chevrons = Path()
                chevrons.move(to: CGPoint(x: xInset, y: yBot - len))
                chevrons.addLine(to: CGPoint(x: xInset, y: yBot - 2))
                chevrons.addLine(to: CGPoint(x: xInset + len, y: yBot + 1))

                chevrons.move(to: CGPoint(x: xRight, y: yBot - len))
                chevrons.addLine(to: CGPoint(x: xRight, y: yBot - 2))
                chevrons.addLine(to: CGPoint(x: xRight - len, y: yBot + 1))

                for dx in stride(from: -68.0, through: 68.0, by: 9.0) where abs(dx) > 22 {
                    chevrons.move(to: CGPoint(x: mid + dx, y: size.height - 5.2))
                    chevrons.addLine(to: CGPoint(x: mid + dx, y: size.height - 2.2))
                }
                context.stroke(chevrons, with: .color(secondary.opacity(0.86)), style: StrokeStyle(lineWidth: 1.45, lineCap: .square))

                // Sculpted angular dark-knight wing crest glowing in signal amber at bottom center!
                let glow = time > 0 ? (0.78 + 0.22 * sin(time * 2.1)) : 0.98
                context.fill(
                    Path(ellipseIn: CGRect(x: mid - 22, y: size.height - 11, width: 44, height: 14)),
                    with: .radialGradient(
                        Gradient(colors: [primary.opacity(0.45 * glow), .clear]),
                        center: CGPoint(x: mid, y: size.height - 4),
                        startRadius: 1,
                        endRadius: 20
                    )
                )
                drawKnightWingCrest(&context, center: CGPoint(x: mid, y: size.height - 4.8), width: 34, height: 7.2, color: primary.opacity(0.96 * glow))
            }
        }
    }

    // MARK: 7. Champagne Rose — Calacatta Rose-Gold Marble, Art Deco Sunburst Fans & Faceted Diamonds

    private func champagneEditorialBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let mid = size.width / 2
            let sweep = time > 0 ? (sin(time * 0.65) * 0.14) : 0.0

            // Satin champagne silk light sweep.
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color.white.opacity(0.66), location: max(0, 0.06 + sweep)),
                        .init(color: .clear, location: min(1, 0.40 + sweep)),
                        .init(color: secondary.opacity(0.26), location: min(1, 0.72 + sweep)),
                        .init(color: Color.white.opacity(0.46), location: 1.0)
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: size.width, y: size.height)
                )
            )

            // Multi-layered Calacatta champagne-gold marble veining interlaced with pearlescent wisps.
            var vein1 = Path()
            vein1.move(to: CGPoint(x: x0, y: size.height * 0.74))
            vein1.addCurve(
                to: CGPoint(x: size.width - x0, y: size.height * 0.22),
                control1: CGPoint(x: size.width * 0.34, y: size.height * 0.90),
                control2: CGPoint(x: size.width * 0.66, y: size.height * 0.06)
            )
            var vein2 = Path()
            vein2.move(to: CGPoint(x: x0 + 24, y: size.height * 0.14))
            vein2.addCurve(
                to: CGPoint(x: size.width - x0 - 12, y: size.height * 0.86),
                control1: CGPoint(x: size.width * 0.42, y: size.height * 0.28),
                control2: CGPoint(x: size.width * 0.62, y: size.height * 0.68)
            )
            context.stroke(vein1, with: .color(secondary.opacity(0.26)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            context.stroke(vein1.offsetBy(dx: 0, dy: 3.5), with: .color(Color.white.opacity(0.54)), style: StrokeStyle(lineWidth: 1.1))
            context.stroke(vein2, with: .color(primary.opacity(0.14)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))

            if isExpanded {
                let left = x0 + 8
                let right = size.width - x0 - 8
                let bottom = size.height - 6

                // Art Deco double-hairline rose-gold architectural frame.
                for inset in [0.0, 3.2] {
                    let l = left + inset
                    let r = right - inset
                    let b = bottom - inset
                    var frame = Path()
                    frame.move(to: CGPoint(x: l, y: 27))
                    frame.addLine(to: CGPoint(x: l, y: b - 12))
                    frame.addQuadCurve(to: CGPoint(x: l + 12, y: b), control: CGPoint(x: l, y: b))
                    frame.addLine(to: CGPoint(x: r - 12, y: b))
                    frame.addQuadCurve(to: CGPoint(x: r, y: b - 12), control: CGPoint(x: r, y: b))
                    frame.addLine(to: CGPoint(x: r, y: 27))
                    context.stroke(
                        frame,
                        with: .color(secondary.opacity(inset == 0 ? 0.90 : 0.44)),
                        style: StrokeStyle(lineWidth: inset == 0 ? 1.25 : 0.72)
                    )
                }

                // Gatsby / Art Deco geometric sunburst fan ornaments etched in both bottom corners.
                for (cx, dir) in [(left + 6, 1.0), (right - 6, -1.0)] {
                    var fan = Path()
                    for ray in 0..<5 {
                        let a = (dir > 0 ? -Double.pi / 2 : -Double.pi) + Double(ray) * (Double.pi / 8.0)
                        let rLen: CGFloat = ray.isMultiple(of: 2) ? 14.5 : 10.5
                        fan.move(to: CGPoint(x: cx, y: bottom - 5))
                        fan.addLine(to: CGPoint(x: cx + cos(a) * rLen, y: bottom - 5 + sin(a) * rLen))
                    }
                    context.stroke(fan, with: .color(secondary.opacity(0.62)), style: StrokeStyle(lineWidth: 0.85, lineCap: .round))
                }

                // Haute couture faceted emerald-cut diamond & Art Deco filigree bar in the open upper-left wing!
                let emblemX = mid - 132
                var wingDeco = Path()
                wingDeco.move(to: CGPoint(x: left + 40, y: 15))
                wingDeco.addLine(to: CGPoint(x: emblemX - 11, y: 15))
                wingDeco.move(to: CGPoint(x: left + 46, y: 12))
                wingDeco.addLine(to: CGPoint(x: emblemX - 15, y: 12))
                wingDeco.move(to: CGPoint(x: left + 46, y: 18))
                wingDeco.addLine(to: CGPoint(x: emblemX - 15, y: 18))
                context.stroke(wingDeco, with: .color(secondary.opacity(0.62)), style: StrokeStyle(lineWidth: 0.85, lineCap: .round))
                drawFacetedDiamond(&context, center: CGPoint(x: emblemX, y: 15), radius: 5.4, fill: primary.opacity(0.88), rim: secondary)
                drawFacetedDiamond(&context, center: CGPoint(x: mid + 115, y: 14), radius: 3.6, fill: secondary.opacity(0.90), rim: .white)

                // Centered Art Deco sunburst rose-gold diamond medallion flanked by graduated satin pearls!
                var sunArc = Path()
                sunArc.addArc(center: CGPoint(x: mid, y: bottom), radius: 11, startAngle: .degrees(190), endAngle: .degrees(350), clockwise: false)
                context.stroke(sunArc, with: .color(secondary.opacity(0.65)), style: StrokeStyle(lineWidth: 0.85))
                drawFacetedDiamond(&context, center: CGPoint(x: mid, y: bottom), radius: 5.8, fill: primary.opacity(0.94), rim: .white)
                for (dx, r) in [(-16.0, 2.8), (16.0, 2.8), (-26.0, 1.8), (26.0, 1.8)] {
                    drawFacetedDiamond(&context, center: CGPoint(x: mid + dx, y: bottom), radius: r, fill: secondary.opacity(0.90), rim: .white.opacity(0.8))
                }
            }
        }
    }

    // MARK: 8. Titanium Silver — Aerospace CNC Brushed Grain, Milled Groove, Vernier Scale & Torx Fasteners

    private func titaniumMetalBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let mid = size.width / 2

            // Ultra-fine horizontal CNC-brushed titanium grain.
            var grain = Path()
            var y: CGFloat = 2
            while y < size.height {
                grain.move(to: CGPoint(x: 0, y: y))
                grain.addLine(to: CGPoint(x: size.width, y: y))
                y += 2.2
            }
            context.stroke(grain, with: .color(Color.white.opacity(0.36)), style: StrokeStyle(lineWidth: 0.6))

            // Anodized diagonal machined studio specular sheen.
            let shift = time > 0 ? sin(time * 0.5) * 0.08 : 0
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color.white.opacity(0.66), location: 0.0),
                        .init(color: .clear, location: 0.28 + shift),
                        .init(color: Color.white.opacity(0.46), location: 0.52 + shift),
                        .init(color: secondary.opacity(0.24), location: 0.85),
                        .init(color: Color.white.opacity(0.38), location: 1.0)
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: size.width, y: size.height)
                )
            )

            if isExpanded {
                let left = x0 + 7
                let right = size.width - x0 - 7
                let bottom = size.height - 6

                // Precision CNC-milled perimeter channel (recessed dark groove + specular bevel).
                var groove = Path()
                groove.move(to: CGPoint(x: left, y: 28))
                groove.addLine(to: CGPoint(x: left, y: bottom - 11))
                groove.addQuadCurve(to: CGPoint(x: left + 11, y: bottom), control: CGPoint(x: left, y: bottom))
                groove.addLine(to: CGPoint(x: right - 11, y: bottom))
                groove.addQuadCurve(to: CGPoint(x: right, y: bottom - 11), control: CGPoint(x: right, y: bottom))
                groove.addLine(to: CGPoint(x: right, y: 28))
                context.stroke(groove, with: .color(secondary.opacity(0.44)), style: StrokeStyle(lineWidth: 1.1))
                context.stroke(groove.offsetBy(dx: 0, dy: 1.0), with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: 0.8))

                // Precision studio serial alignment bars & anodized cobalt index dot in the open upper-left wing!
                for idx in 0..<5 {
                    let bx = left + 40 + CGFloat(idx) * 4.2
                    context.fill(
                        Path(roundedRect: CGRect(x: bx, y: 11.5, width: 1.6, height: idx == 0 ? 7.5 : 5.0), cornerRadius: 0.5),
                        with: .color(secondary.opacity(0.65))
                    )
                }
                let indexCenter = CGPoint(x: mid - 130, y: 15)
                context.stroke(
                    Path(ellipseIn: CGRect(x: indexCenter.x - 5.2, y: indexCenter.y - 5.2, width: 10.4, height: 10.4)),
                    with: .color(secondary.opacity(0.70)),
                    style: StrokeStyle(lineWidth: 0.9)
                )
                context.fill(
                    Path(ellipseIn: CGRect(x: indexCenter.x - 2.3, y: indexCenter.y - 2.3, width: 4.6, height: 4.6)),
                    with: .color(primary.opacity(0.90))
                )
                context.fill(
                    Path(ellipseIn: CGRect(x: mid + 114, y: 13.2, width: 3.4, height: 3.4)),
                    with: .color(primary.opacity(0.75))
                )

                // Precision vernier millimeter calibration ruler ticks + sapphire-blue zero-index triangle at bottom center.
                var scale = Path()
                for idx in -18...18 {
                    let tx = mid + CGFloat(idx) * 6.5
                    let h: CGFloat = idx == 0 ? 6.5 : (idx % 4 == 0 ? 5.2 : 2.8)
                    scale.move(to: CGPoint(x: tx, y: size.height - 2.2))
                    scale.addLine(to: CGPoint(x: tx, y: size.height - 2.2 - h))
                }
                context.stroke(scale, with: .color(secondary.opacity(0.74)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
                var indexTri = Path()
                indexTri.move(to: CGPoint(x: mid, y: size.height - 9.2))
                indexTri.addLine(to: CGPoint(x: mid - 3.2, y: size.height - 5.4))
                indexTri.addLine(to: CGPoint(x: mid + 3.2, y: size.height - 5.4))
                indexTri.closeSubpath()
                context.fill(indexTri, with: .color(primary.opacity(0.92)))

                // Realistic CNC machined titanium hex/Torx precision fasteners in corners.
                for pt in [
                    CGPoint(x: x0 + 13, y: size.height - 13),
                    CGPoint(x: size.width - x0 - 13, y: size.height - 13),
                    CGPoint(x: x0 + 11, y: 31),
                    CGPoint(x: size.width - x0 - 11, y: 31)
                ] {
                    context.fill(Path(ellipseIn: CGRect(x: pt.x - 3.2, y: pt.y - 3.2, width: 6.4, height: 6.4)), with: .color(secondary.opacity(0.55)))
                    context.stroke(Path(ellipseIn: CGRect(x: pt.x - 3.2, y: pt.y - 3.2, width: 6.4, height: 6.4)), with: .color(.white.opacity(0.90)), style: StrokeStyle(lineWidth: 0.75))
                    // Tiny machined socket slot
                    var slot = Path()
                    slot.move(to: CGPoint(x: pt.x - 1.5, y: pt.y - 1.5))
                    slot.addLine(to: CGPoint(x: pt.x + 1.5, y: pt.y + 1.5))
                    context.stroke(slot, with: .color(primary.opacity(0.70)), style: StrokeStyle(lineWidth: 0.85, lineCap: .round))
                }
            }
        }
    }

    // MARK: 9. Matcha Cream — Kyoto Ceramic Glaze, Branched Gold Kintsugi, Steaming Chawan, Bamboo & Zen Ensō

    private func matchaOrganicBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let mid = size.width / 2
            let sway = time > 0 ? sin(time * 0.8) * 4.5 : 0
            let kintsugiGold = Color(red: 0.82, green: 0.65, blue: 0.24)
            let kintsugiBright = Color(red: 0.96, green: 0.85, blue: 0.48)

            // Double-layered Kyoto ceremonial matcha-latte & oat-milk ceramic glaze waves.
            var waveBack = Path()
            waveBack.move(to: CGPoint(x: 0, y: size.height))
            waveBack.addLine(to: CGPoint(x: 0, y: size.height * 0.62 - sway * 0.6))
            waveBack.addCurve(
                to: CGPoint(x: size.width, y: size.height * 0.56 + sway * 0.6),
                control1: CGPoint(x: size.width * 0.32, y: size.height * 0.78),
                control2: CGPoint(x: size.width * 0.66, y: size.height * 0.42)
            )
            waveBack.addLine(to: CGPoint(x: size.width, y: size.height))
            waveBack.closeSubpath()
            context.fill(waveBack, with: .color(secondary.opacity(0.16)))

            var wave = Path()
            wave.move(to: CGPoint(x: 0, y: size.height))
            wave.addLine(to: CGPoint(x: 0, y: size.height * 0.70 + sway))
            wave.addCurve(
                to: CGPoint(x: size.width, y: size.height * 0.64 - sway),
                control1: CGPoint(x: size.width * 0.35, y: size.height * 0.50 - sway),
                control2: CGPoint(x: size.width * 0.68, y: size.height * 0.88 + sway)
            )
            wave.addLine(to: CGPoint(x: size.width, y: size.height))
            wave.closeSubpath()

            context.fill(
                wave,
                with: .linearGradient(
                    Gradient(colors: [secondary.opacity(0.36), primary.opacity(0.24)]),
                    startPoint: CGPoint(x: size.width * 0.5, y: size.height * 0.52),
                    endPoint: CGPoint(x: size.width * 0.5, y: size.height)
                )
            )

            // Branched gleaming gold-leaf kintsugi ceramic seam with metallic highlight!
            var kintsugi = Path()
            kintsugi.move(to: CGPoint(x: 0, y: size.height * 0.70 + sway))
            kintsugi.addCurve(
                to: CGPoint(x: size.width, y: size.height * 0.64 - sway),
                control1: CGPoint(x: size.width * 0.35, y: size.height * 0.50 - sway),
                control2: CGPoint(x: size.width * 0.68, y: size.height * 0.88 + sway)
            )
            // Delicate upper-right branching gold kintsugi crack
            kintsugi.move(to: CGPoint(x: size.width * 0.84, y: size.height * 0.71 - sway * 0.5))
            kintsugi.addQuadCurve(
                to: CGPoint(x: size.width - x0 - 4, y: size.height * 0.42),
                control: CGPoint(x: size.width * 0.90, y: size.height * 0.56)
            )
            context.stroke(kintsugi, with: .color(kintsugiGold.opacity(0.76)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            context.stroke(kintsugi, with: .color(kintsugiBright.opacity(0.65)), style: StrokeStyle(lineWidth: 0.55, lineCap: .round))

            // Artisanal Raku stoneware clay micro-speckles.
            let speckles: [(Double, Double, CGFloat)] = [
                (0.08, 0.24, 1.3), (0.16, 0.84, 1.6), (0.28, 0.90, 1.1),
                (0.42, 0.16, 1.2), (0.62, 0.89, 1.2), (0.74, 0.88, 1.5),
                (0.86, 0.26, 1.2), (0.92, 0.76, 1.6), (0.95, 0.40, 1.1)
            ]
            for (rx, ry, r) in speckles {
                let pt = CGPoint(x: x0 + (size.width - x0 * 2) * rx, y: size.height * ry)
                context.fill(
                    Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                    with: .color(Color(red: 0.42, green: 0.36, blue: 0.26).opacity(0.32))
                )
            }

            if isExpanded {
                // Miniature steaming Kyoto matcha chawan (tea bowl) tucked cleanly in the open upper-left wing!
                let bowl = CGPoint(x: mid - 130, y: 18)
                var chawan = Path()
                chawan.move(to: CGPoint(x: bowl.x - 8, y: bowl.y - 3))
                chawan.addLine(to: CGPoint(x: bowl.x + 8, y: bowl.y - 3))
                chawan.addCurve(
                    to: CGPoint(x: bowl.x + 4.5, y: bowl.y + 4),
                    control1: CGPoint(x: bowl.x + 8, y: bowl.y + 2),
                    control2: CGPoint(x: bowl.x + 6, y: bowl.y + 4)
                )
                chawan.addLine(to: CGPoint(x: bowl.x - 4.5, y: bowl.y + 4))
                chawan.addCurve(
                    to: CGPoint(x: bowl.x - 8, y: bowl.y - 3),
                    control1: CGPoint(x: bowl.x - 6, y: bowl.y + 4),
                    control2: CGPoint(x: bowl.x - 8, y: bowl.y + 2)
                )
                chawan.closeSubpath()
                context.fill(chawan, with: .color(primary.opacity(0.84)))
                // Matcha foam lip & delicate gold kintsugi line across bowl
                context.fill(
                    Path(ellipseIn: CGRect(x: bowl.x - 7.4, y: bowl.y - 4.2, width: 14.8, height: 2.6)),
                    with: .color(Color(red: 0.62, green: 0.80, blue: 0.46))
                )
                // Gentle rising steam wisps above the tea bowl
                let steamShift = time > 0 ? sin(time * 1.8) * 1.2 : 0
                var steam = Path()
                for dx in [-2.6, 2.2] {
                    steam.move(to: CGPoint(x: bowl.x + dx, y: bowl.y - 5.5))
                    steam.addQuadCurve(
                        to: CGPoint(x: bowl.x + dx + steamShift, y: bowl.y - 11.5),
                        control: CGPoint(x: bowl.x + dx - 2.2, y: bowl.y - 8.5)
                    )
                }
                context.stroke(steam, with: .color(primary.opacity(0.50)), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))

                // Graceful Kyoto bamboo stalk segments framing the left & right side edges.
                for (bx, dir) in [(x0 + 6.5, CGFloat(1)), (size.width - x0 - 6.5, CGFloat(-1))] {
                    var stalk = Path()
                    stalk.move(to: CGPoint(x: bx, y: 34))
                    stalk.addLine(to: CGPoint(x: bx, y: size.height - 22))
                    context.stroke(stalk, with: .color(primary.opacity(0.28)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    // Bamboo nodes + small sprouting leaves
                    for ny in stride(from: CGFloat(54), to: size.height - 26, by: 36) {
                        var node = Path()
                        node.move(to: CGPoint(x: bx - 2.2, y: ny))
                        node.addLine(to: CGPoint(x: bx + 2.2, y: ny))
                        context.stroke(node, with: .color(primary.opacity(0.45)), style: StrokeStyle(lineWidth: 1.2))
                        var bLeaf = Path()
                        bLeaf.move(to: CGPoint(x: bx, y: ny))
                        bLeaf.addQuadCurve(to: CGPoint(x: bx + dir * 7.5, y: ny - 4.5), control: CGPoint(x: bx + dir * 4, y: ny - 4.5))
                        bLeaf.addQuadCurve(to: CGPoint(x: bx, y: ny), control: CGPoint(x: bx + dir * 3.5, y: ny - 0.5))
                        context.fill(bLeaf, with: .color(primary.opacity(0.38)))
                    }
                }

                // Centered hand-brushed Zen Ensō circle with tiny golden kintsugi dot at bottom center!
                var enso = Path()
                enso.addArc(
                    center: CGPoint(x: mid, y: size.height - 8),
                    radius: 5.2,
                    startAngle: .degrees(-40),
                    endAngle: .degrees(290),
                    clockwise: false
                )
                context.stroke(enso, with: .color(primary.opacity(0.68)), style: StrokeStyle(lineWidth: 1.65, lineCap: .round))
                context.fill(
                    Path(ellipseIn: CGRect(x: mid + 4.4, y: size.height - 12.2, width: 2.4, height: 2.4)),
                    with: .color(kintsugiGold)
                )

                // Lush twin matcha tea-leaf sprigs & tiny cream blossoms nestled in bottom corners.
                drawTeaLeafSprig(&context, at: CGPoint(x: x0 + 18, y: size.height - 13), flip: false, color: primary.opacity(0.64))
                drawTeaLeafSprig(&context, at: CGPoint(x: size.width - x0 - 18, y: size.height - 13), flip: true, color: primary.opacity(0.64))
                for pt in [CGPoint(x: x0 + 12, y: size.height - 9), CGPoint(x: size.width - x0 - 12, y: size.height - 9)] {
                    context.fill(Path(ellipseIn: CGRect(x: pt.x - 2.4, y: pt.y - 2.4, width: 4.8, height: 4.8)), with: .color(.white.opacity(0.92)))
                    context.fill(Path(ellipseIn: CGRect(x: pt.x - 1.1, y: pt.y - 1.1, width: 2.2, height: 2.2)), with: .color(kintsugiGold))
                }
            }
        }
    }

    // MARK: 10. Enchanted Forest — Multi-Curtain Aurora, Crescent Moon, Pine Silhouette, Glowing Mushrooms & Fireflies

    private func enchantedFirefliesBackdrop(time: TimeInterval) -> some View {
        Canvas { context, size in
            let x0 = flareInset
            let mid = size.width / 2
            let wave = time > 0 ? sin(time * 0.7) * 14 : 0
            let aqua = Color(red: 0.22, green: 0.84, blue: 0.96)
            let mysticViolet = Color(red: 0.56, green: 0.42, blue: 0.98)

            // Multi-curtain shimmering Northern Lights / Aurora Borealis ribbons across the midnight forest sky.
            var aurora1 = Path()
            aurora1.move(to: CGPoint(x: 0, y: size.height * 0.26 + wave * 0.4))
            aurora1.addCurve(
                to: CGPoint(x: size.width, y: size.height * 0.16 - wave * 0.4),
                control1: CGPoint(x: size.width * 0.30, y: size.height * 0.04 - wave),
                control2: CGPoint(x: size.width * 0.68, y: size.height * 0.42 + wave)
            )
            aurora1.addLine(to: CGPoint(x: size.width, y: size.height * 0.48))
            aurora1.addCurve(
                to: CGPoint(x: 0, y: size.height * 0.56),
                control1: CGPoint(x: size.width * 0.68, y: size.height * 0.70 + wave),
                control2: CGPoint(x: size.width * 0.30, y: size.height * 0.32 - wave)
            )
            aurora1.closeSubpath()
            context.fill(
                aurora1,
                with: .linearGradient(
                    Gradient(colors: [primary.opacity(0.28), aqua.opacity(0.22), mysticViolet.opacity(0.18)]),
                    startPoint: CGPoint(x: 0, y: size.height * 0.10),
                    endPoint: CGPoint(x: size.width, y: size.height * 0.60)
                )
            )

            // Secondary golden-emerald aurora veil near the horizon.
            var aurora2 = Path()
            aurora2.move(to: CGPoint(x: 0, y: size.height * 0.68 - wave * 0.2))
            aurora2.addCurve(
                to: CGPoint(x: size.width, y: size.height * 0.58 + wave * 0.2),
                control1: CGPoint(x: size.width * 0.38, y: size.height * 0.46),
                control2: CGPoint(x: size.width * 0.72, y: size.height * 0.80)
            )
            aurora2.addLine(to: CGPoint(x: size.width, y: size.height))
            aurora2.addLine(to: CGPoint(x: 0, y: size.height))
            aurora2.closeSubpath()
            context.fill(
                aurora2,
                with: .linearGradient(
                    Gradient(colors: [primary.opacity(0.16), .clear]),
                    startPoint: CGPoint(x: mid, y: size.height * 0.55),
                    endPoint: CGPoint(x: mid, y: size.height)
                )
            )

            if isExpanded {
                let botY = size.height - 6

                // Misty pine-tree woodland horizon silhouette subtly framing the lower left & right corners.
                var pines = Path()
                let treeSpecs: [(CGFloat, CGFloat)] = [
                    (x0 + 10, 16), (x0 + 21, 12), (x0 + 30, 9),
                    (size.width - x0 - 10, 16), (size.width - x0 - 20, 13), (size.width - x0 - 30, 9)
                ]
                for (tx, th) in treeSpecs {
                    pines.move(to: CGPoint(x: tx, y: size.height - th))
                    pines.addLine(to: CGPoint(x: tx - th * 0.42, y: size.height))
                    pines.addLine(to: CGPoint(x: tx + th * 0.42, y: size.height))
                    pines.closeSubpath()
                }
                context.fill(pines, with: .color(Color(red: 0.02, green: 0.10, blue: 0.09).opacity(0.65)))

                // Silhouetted luminous emerald forest fern fronds framing lower corners.
                drawTeaLeafSprig(&context, at: CGPoint(x: x0 + 20, y: size.height - 13), flip: false, color: primary.opacity(0.60))
                drawTeaLeafSprig(&context, at: CGPoint(x: size.width - x0 - 20, y: size.height - 13), flip: true, color: primary.opacity(0.60))

                // Adorable bioluminescent twin glowing fairy mushrooms tucked cleanly in the open upper-left
                // woodland wing so they glow unobstructed across Home, System, and Buddy tabs!
                for (mx, my, scale, capColor) in [
                    (x0 + 54, CGFloat(21), CGFloat(1.05), aqua),
                    (x0 + 64, CGFloat(21.5), CGFloat(0.76), primary)
                ] {
                    context.fill(
                        Path(ellipseIn: CGRect(x: mx - 8 * scale, y: my - 11 * scale, width: 16 * scale, height: 14 * scale)),
                        with: .radialGradient(
                            Gradient(colors: [capColor.opacity(0.48), .clear]),
                            center: CGPoint(x: mx, y: my - 5 * scale),
                            startRadius: 0,
                            endRadius: 8 * scale
                        )
                    )
                    context.fill(
                        Path(roundedRect: CGRect(x: mx - 1.3 * scale, y: my - 5.5 * scale, width: 2.6 * scale, height: 6 * scale), cornerRadius: 1),
                        with: .color(Color(red: 0.85, green: 0.96, blue: 0.90).opacity(0.88))
                    )
                    var cap = Path()
                    cap.addArc(center: CGPoint(x: mx, y: my - 5.0 * scale), radius: 5.0 * scale, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                    cap.closeSubpath()
                    context.fill(cap, with: .color(capColor.opacity(0.95)))
                    context.fill(
                        Path(ellipseIn: CGRect(x: mx - 2.0 * scale, y: my - 8.2 * scale, width: 1.5 * scale, height: 1.5 * scale)),
                        with: .color(.white.opacity(0.94))
                    )
                    context.fill(
                        Path(ellipseIn: CGRect(x: mx + 1.0 * scale, y: my - 7.4 * scale, width: 1.2 * scale, height: 1.2 * scale)),
                        with: .color(secondary.opacity(0.96))
                    )
                }

                // Glowing golden crescent moon with lunar halo & orbiting constellation stars in open upper-left wing!
                let moonCenter = CGPoint(x: mid - 130, y: 14)
                context.fill(
                    Path(ellipseIn: CGRect(x: moonCenter.x - 12, y: moonCenter.y - 12, width: 24, height: 24)),
                    with: .radialGradient(
                        Gradient(colors: [secondary.opacity(0.42), .clear]),
                        center: moonCenter,
                        startRadius: 1,
                        endRadius: 12
                    )
                )
                context.fill(
                    Path(ellipseIn: CGRect(x: moonCenter.x - 5.5, y: moonCenter.y - 5.5, width: 11, height: 11)),
                    with: .color(secondary.opacity(0.95))
                )
                context.fill(
                    Path(ellipseIn: CGRect(x: moonCenter.x - 2.6, y: moonCenter.y - 6.4, width: 9.8, height: 9.8)),
                    with: .color(Color(red: 0.032, green: 0.175, blue: 0.155))
                )
                context.fill(Self.fourPointStar(center: CGPoint(x: moonCenter.x + 9, y: 10), radius: 3.0), with: .color(.white.opacity(0.92)))
                context.fill(Self.fourPointStar(center: CGPoint(x: moonCenter.x - 12, y: 18), radius: 2.4), with: .color(primary.opacity(0.90)))
                context.fill(Self.fourPointStar(center: CGPoint(x: mid + 115, y: 13), radius: 3.6), with: .color(secondary.opacity(0.92)))

                // Centered glowing woodland crystal-and-leaf medallion at bottom center.
                drawFacetedDiamond(&context, center: CGPoint(x: mid, y: botY - 1), radius: 4.5, fill: primary.opacity(0.92), rim: secondary)

                // Multi-layer drifting golden & aqua fireflies with luminous fairy halos.
                let fireflies: [(Double, Double, CGFloat, Double, Color)] = [
                    (0.06, 0.86, 3.0, 0.0, secondary),
                    (0.13, 0.92, 2.0, 1.1, primary),
                    (0.05, 0.56, 2.0, 2.3, secondary),
                    (0.94, 0.84, 3.0, 0.6, secondary),
                    (0.87, 0.92, 2.0, 1.9, aqua),
                    (0.95, 0.52, 1.9, 3.0, secondary),
                    (0.32, 0.94, 1.7, 1.5, secondary),
                    (0.68, 0.94, 1.7, 0.3, primary),
                    (0.18, 0.14, 1.8, 0.8, secondary)
                ]
                for (rx, ry, r, phase, tint) in fireflies {
                    let glow = time > 0 ? (0.45 + 0.55 * sin(time * 2.1 + phase)) : 0.94
                    let dx = time > 0 ? cos(time * 0.9 + phase) * 5 : 0
                    let dy = time > 0 ? sin(time * 1.1 + phase) * 5 : 0
                    let pt = CGPoint(x: x0 + (size.width - x0 * 2) * rx + dx, y: size.height * ry + dy)

                    context.fill(
                        Path(ellipseIn: CGRect(x: pt.x - r * 4.2, y: pt.y - r * 4.2, width: r * 8.4, height: r * 8.4)),
                        with: .radialGradient(
                            Gradient(colors: [tint.opacity(0.75 * glow), .clear]),
                            center: pt,
                            startRadius: 0,
                            endRadius: r * 4.2
                        )
                    )
                    context.fill(
                        Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                        with: .color(Color(red: 1.0, green: 0.97, blue: 0.78).opacity(0.96 * glow))
                    )
                }
            }
        }
    }

    // MARK: Vector Art Helpers

    private func drawPixelCornerBracket(
        _ context: inout GraphicsContext,
        x: CGFloat,
        y: CGFloat,
        dirX: CGFloat,
        dirY: CGFloat,
        px: CGFloat,
        color: Color
    ) {
        let blocks: [(CGFloat, CGFloat)] = [
            (0, 0), (1, 0), (2, 0), (3, 0),
            (0, 1), (0, 2), (0, 3)
        ]
        for (bx, by) in blocks {
            let rx = x + dirX * bx * px - (dirX < 0 ? px : 0)
            let ry = y + dirY * by * px - (dirY < 0 ? px : 0)
            context.fill(Path(CGRect(x: rx, y: ry, width: px, height: px)), with: .color(color.opacity(0.92)))
        }
    }

    private func drawPixelHeart(_ context: inout GraphicsContext, origin: CGPoint, px: CGFloat, color: Color) {
        let rows = [
            "0110110",
            "1111111",
            "1111111",
            "0111110",
            "0011100",
            "0001000"
        ]
        for (r, row) in rows.enumerated() {
            for (c, ch) in row.enumerated() where ch == "1" {
                let rect = CGRect(x: origin.x + CGFloat(c) * px, y: origin.y + CGFloat(r) * px, width: px, height: px)
                let fill = (r == 1 && c == 1) ? Color.white.opacity(0.9) : color.opacity(0.92)
                context.fill(Path(rect), with: .color(fill))
            }
        }
    }

    private func drawPixelCoin(_ context: inout GraphicsContext, origin: CGPoint, px: CGFloat, gold: Color) {
        let rows = [
            "01110",
            "11211",
            "11211",
            "11211",
            "11211",
            "01110"
        ]
        for (r, row) in rows.enumerated() {
            for (c, ch) in row.enumerated() where ch != "0" {
                let rect = CGRect(x: origin.x + CGFloat(c) * px, y: origin.y + CGFloat(r) * px, width: px, height: px)
                let fill = ch == "2" ? Color.white.opacity(0.88) : gold.opacity(0.94)
                context.fill(Path(rect), with: .color(fill))
            }
        }
    }

    private func drawPixelStar(_ context: inout GraphicsContext, center: CGPoint, px: CGFloat, color: Color) {
        let offsets: [(CGFloat, CGFloat)] = [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)]
        for (dx, dy) in offsets {
            context.fill(
                Path(CGRect(x: center.x + dx * px, y: center.y + dy * px, width: px, height: px)),
                with: .color(dx == 0 && dy == 0 ? .white : color)
            )
        }
    }

    private func drawPixelCloud(_ context: inout GraphicsContext, origin: CGPoint, px: CGFloat) {
        let rows = [
            "00111000",
            "01111110",
            "11111111",
            "02222220"
        ]
        for (r, row) in rows.enumerated() {
            for (c, ch) in row.enumerated() where ch != "0" {
                let rect = CGRect(x: origin.x + CGFloat(c) * px, y: origin.y + CGFloat(r) * px, width: px, height: px)
                let fill = ch == "1" ? Color.white.opacity(0.92) : Color(red: 0.85, green: 0.82, blue: 0.96).opacity(0.75)
                context.fill(Path(rect), with: .color(fill))
            }
        }
    }

    private func drawPixelGem(_ context: inout GraphicsContext, origin: CGPoint, px: CGFloat, main: Color, highlight: Color) {
        let rows = [
            "0011100",
            "0121110",
            "1211111",
            "0111110",
            "0011100",
            "0001000"
        ]
        for (r, row) in rows.enumerated() {
            for (c, ch) in row.enumerated() where ch != "0" {
                let rect = CGRect(x: origin.x + CGFloat(c) * px, y: origin.y + CGFloat(r) * px, width: px, height: px)
                let fill = ch == "2" ? highlight.opacity(0.95) : main.opacity(0.94)
                context.fill(Path(rect), with: .color(fill))
            }
        }
    }

    private func drawPixelDPad(_ context: inout GraphicsContext, origin: CGPoint, px: CGFloat, color: Color, highlight: Color) {
        let rows = [
            "001100",
            "001100",
            "112211",
            "112211",
            "001100",
            "001100"
        ]
        for (r, row) in rows.enumerated() {
            for (c, ch) in row.enumerated() where ch != "0" {
                let rect = CGRect(x: origin.x + CGFloat(c) * px, y: origin.y + CGFloat(r) * px, width: px, height: px)
                let fill = ch == "2" ? highlight.opacity(0.85) : color.opacity(0.72)
                context.fill(Path(rect), with: .color(fill))
            }
        }
    }

    private func drawMiniHeart(_ context: inout GraphicsContext, center: CGPoint, size: CGFloat, color: Color) {
        var p = Path()
        let bottom = CGPoint(x: center.x, y: center.y + size)
        p.move(to: bottom)
        p.addCurve(
            to: CGPoint(x: center.x, y: center.y - size * 0.45),
            control1: CGPoint(x: center.x - size * 1.5, y: center.y - size * 0.1),
            control2: CGPoint(x: center.x - size * 0.6, y: center.y - size * 1.3)
        )
        p.addCurve(
            to: bottom,
            control1: CGPoint(x: center.x + size * 0.6, y: center.y - size * 1.3),
            control2: CGPoint(x: center.x + size * 1.5, y: center.y - size * 0.1)
        )
        context.fill(p, with: .color(color))
    }

    private func drawKnightWingCrest(_ context: inout GraphicsContext, center: CGPoint, width: CGFloat, height: CGFloat, color: Color) {
        let hw = width / 2
        let hh = height / 2
        var crest = Path()
        crest.move(to: CGPoint(x: center.x - hw, y: center.y + hh * 0.15))
        crest.addLine(to: CGPoint(x: center.x - hw * 0.56, y: center.y - hh * 0.85))
        crest.addLine(to: CGPoint(x: center.x - hw * 0.24, y: center.y - hh * 0.25))
        crest.addLine(to: CGPoint(x: center.x, y: center.y - hh))
        crest.addLine(to: CGPoint(x: center.x + hw * 0.24, y: center.y - hh * 0.25))
        crest.addLine(to: CGPoint(x: center.x + hw * 0.56, y: center.y - hh * 0.85))
        crest.addLine(to: CGPoint(x: center.x + hw, y: center.y + hh * 0.15))
        crest.addLine(to: CGPoint(x: center.x + hw * 0.42, y: center.y + hh * 0.40))
        crest.addLine(to: CGPoint(x: center.x, y: center.y + hh))
        crest.addLine(to: CGPoint(x: center.x - hw * 0.42, y: center.y + hh * 0.40))
        crest.closeSubpath()
        context.fill(crest, with: .color(color))
    }

    private func drawFacetedDiamond(_ context: inout GraphicsContext, center: CGPoint, radius: CGFloat, fill: Color, rim: Color) {
        var diamond = Path()
        diamond.move(to: CGPoint(x: center.x, y: center.y - radius))
        diamond.addLine(to: CGPoint(x: center.x + radius, y: center.y))
        diamond.addLine(to: CGPoint(x: center.x, y: center.y + radius))
        diamond.addLine(to: CGPoint(x: center.x - radius, y: center.y))
        diamond.closeSubpath()
        context.fill(diamond, with: .color(fill))
        context.stroke(diamond, with: .color(rim.opacity(0.82)), style: StrokeStyle(lineWidth: 0.7))
        // Inner facet glint
        var facet = Path()
        facet.move(to: CGPoint(x: center.x, y: center.y - radius * 0.52))
        facet.addLine(to: CGPoint(x: center.x + radius * 0.52, y: center.y))
        facet.addLine(to: CGPoint(x: center.x, y: center.y + radius * 0.52))
        facet.addLine(to: CGPoint(x: center.x - radius * 0.52, y: center.y))
        facet.closeSubpath()
        context.fill(facet, with: .color(.white.opacity(0.42)))
    }

    private func drawTeaLeafSprig(_ context: inout GraphicsContext, at base: CGPoint, flip: Bool, color: Color) {
        let dir: CGFloat = flip ? -1 : 1
        var stem = Path()
        stem.move(to: CGPoint(x: base.x - dir * 8, y: base.y + 4))
        stem.addQuadCurve(
            to: CGPoint(x: base.x + dir * 16, y: base.y - 6),
            control: CGPoint(x: base.x + dir * 4, y: base.y + 2)
        )
        context.stroke(stem, with: .color(color), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))

        let leaves: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: base.x + dir * 2, y: base.y + 1), flip ? -2.3 : -0.8, 10),
            (CGPoint(x: base.x + dir * 10, y: base.y - 3), flip ? -1.9 : -1.2, 8.5),
            (CGPoint(x: base.x + dir * 6, y: base.y + 2), flip ? 2.6 : 0.45, 9)
        ]
        for (pos, angle, len) in leaves {
            var lc = context
            lc.translateBy(x: pos.x, y: pos.y)
            lc.rotate(by: .radians(angle))
            var leaf = Path()
            leaf.move(to: .zero)
            leaf.addQuadCurve(to: CGPoint(x: len, y: 0), control: CGPoint(x: len * 0.5, y: -len * 0.36))
            leaf.addQuadCurve(to: .zero, control: CGPoint(x: len * 0.5, y: len * 0.36))
            lc.fill(leaf, with: .color(color))
        }
    }

    private func drawSakuraFlower(
        _ context: inout GraphicsContext,
        at center: CGPoint,
        radius: CGFloat,
        primary: Color,
        secondary: Color
    ) {
        var flower = context
        flower.translateBy(x: center.x, y: center.y)
        for index in 0..<5 {
            var petal = flower
            petal.rotate(by: .radians(Double(index) / 5.0 * 2 * .pi))
            petal.translateBy(x: 0, y: -radius * 0.55)
            petal.fill(
                Self.sakuraPetal(size: radius * 0.58),
                with: .linearGradient(
                    Gradient(colors: [Color.white.opacity(0.96), secondary.opacity(0.90)]),
                    startPoint: CGPoint(x: 0, y: -radius * 0.5),
                    endPoint: CGPoint(x: 0, y: radius * 0.5)
                )
            )
        }
        flower.fill(
            Path(ellipseIn: CGRect(x: -radius * 0.24, y: -radius * 0.24, width: radius * 0.48, height: radius * 0.48)),
            with: .color(Color(red: 1.0, green: 0.85, blue: 0.35))
        )
        flower.fill(
            Path(ellipseIn: CGRect(x: -radius * 0.14, y: -radius * 0.14, width: radius * 0.28, height: radius * 0.28)),
            with: .color(primary.opacity(0.88))
        )
    }

    private static func fourPointStar(center: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: center.x, y: center.y - radius))
        path.addQuadCurve(to: CGPoint(x: center.x + radius, y: center.y), control: center)
        path.addQuadCurve(to: CGPoint(x: center.x, y: center.y + radius), control: center)
        path.addQuadCurve(to: CGPoint(x: center.x - radius, y: center.y), control: center)
        path.addQuadCurve(to: CGPoint(x: center.x, y: center.y - radius), control: center)
        path.closeSubpath()
        return path
    }

    private static func sakuraPetal(size: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size))
        path.addCurve(
            to: CGPoint(x: -size * 0.24, y: -size * 0.85),
            control1: CGPoint(x: -size * 0.88, y: size * 0.45),
            control2: CGPoint(x: -size * 0.82, y: -size * 0.55)
        )
        path.addLine(to: CGPoint(x: 0, y: -size * 0.54))
        path.addLine(to: CGPoint(x: size * 0.24, y: -size * 0.85))
        path.addCurve(
            to: CGPoint(x: 0, y: size),
            control1: CGPoint(x: size * 0.82, y: -size * 0.55),
            control2: CGPoint(x: size * 0.88, y: size * 0.45)
        )
        path.closeSubpath()
        return path
    }
}

// MARK: - Framed Hardware Camera Cutout Bezel

/// On notched MacBooks, expressive full-surface themes frame the physical black
/// camera housing as an integrated hardware/jewelry centerpiece matching each
/// theme's exact motif (royal crown jewel, Reactor HUD slit, 8-bit pixel bezel,
/// neon tube outline, sakura blossom charm, etc.).
struct NotchCameraCutoutFrame: View {
    let notchSize: CGSize
    let theme: Theme.Resolved

    var body: some View {
        let isPixel = theme.style.isPixelStyle
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: isPixel ? 2 : 11,
            bottomTrailingRadius: isPixel ? 2 : 11,
            topTrailingRadius: 0,
            style: .continuous
        )

        ZStack(alignment: .bottom) {
            shape
                .fill(Color.black)
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.black,
                                theme.secondaryAccent.opacity(theme.isLightSurface ? 0.85 : 0.72),
                                theme.accent.opacity(theme.isLightSurface ? 0.65 : 0.82)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: isPixel ? 2.0 : (theme.isLightSurface ? 1.4 : 1.15)
                    )
                )
                .shadow(
                    color: theme.isLightSurface
                        ? theme.primaryInk.opacity(0.24)
                        : theme.accent.opacity(0.28),
                    radius: 6,
                    y: 2
                )

            // Signature micro-ornament integrated cleanly along the bottom rim of the bezel.
            if notchSize.width >= 90 {
                bezelOrnament
                    .offset(y: 2.5)
            }
        }
        .frame(width: notchSize.width, height: notchSize.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var bezelOrnament: some View {
        switch theme.style {
        case .princess:
            // Jeweled golden tiara gem flanked by rose-diamond pearls on the bezel rim.
            HStack(spacing: 4) {
                Circle().fill(theme.accent).frame(width: 2.4, height: 2.4)
                Circle().fill(Color.white).frame(width: 2.8, height: 2.8)
                Image(systemName: "crown.fill")
                    .font(.system(size: 8.0, weight: .bold))
                    .foregroundStyle(theme.secondaryAccent)
                    .shadow(color: theme.secondaryAccent.opacity(0.75), radius: 2.5)
                Circle().fill(Color.white).frame(width: 2.8, height: 2.8)
                Circle().fill(theme.accent).frame(width: 2.4, height: 2.4)
            }
        case .sakura:
            // Miniature 5-petal pink sakura blossom with golden stamen nestled on the camera bezel.
            HStack(spacing: 3.5) {
                Circle().fill(Color.white.opacity(0.85)).frame(width: 2.2, height: 2.2)
                Image(systemName: "camera.macro")
                    .font(.system(size: 8.0, weight: .bold))
                    .foregroundStyle(theme.secondaryAccent)
                    .shadow(color: theme.accent.opacity(0.55), radius: 2)
                Circle().fill(Color.white.opacity(0.85)).frame(width: 2.2, height: 2.2)
            }
        case .reactor:
            // Glowing arc-cyan visor slit with white-hot Arc Reactor center dot & gold armor bars.
            HStack(spacing: 3) {
                Capsule().fill(theme.secondaryAccent).frame(width: 11, height: 2.0)
                ZStack {
                    Capsule().fill(theme.accent).frame(width: 20, height: 2.8)
                        .shadow(color: theme.accent, radius: 3.5)
                    Circle().fill(Color.white).frame(width: 2.4, height: 2.4)
                }
                Capsule().fill(theme.secondaryAccent).frame(width: 11, height: 2.0)
            }
        case .titanium:
            // Precision CNC optical platinum bar with sapphire-cobalt index dot.
            HStack(spacing: 4) {
                Capsule().fill(Color.white.opacity(0.75)).frame(width: 12, height: 1.5)
                Circle().fill(theme.accent).frame(width: 3.4, height: 3.4)
                Capsule().fill(Color.white.opacity(0.75)).frame(width: 12, height: 1.5)
            }
        case .pixelArcade:
            // Classic 8-bit 3-pixel arcade status LEDs (mint, gold, coral).
            HStack(spacing: 3) {
                Rectangle().fill(theme.accent).frame(width: 4, height: 4)
                Rectangle().fill(theme.secondaryAccent).frame(width: 4, height: 4)
                Rectangle().fill(Color(red: 1.0, green: 0.30, blue: 0.48)).frame(width: 4, height: 4)
            }
        case .pixelPastel:
            // Kawaii pastel 3-pixel gem trio (strawberry, lemon, mint).
            HStack(spacing: 3) {
                Rectangle().fill(theme.accent).frame(width: 4, height: 4)
                Rectangle().fill(Color(red: 1.0, green: 0.85, blue: 0.38)).frame(width: 4, height: 4)
                Rectangle().fill(theme.secondaryAccent).frame(width: 4, height: 4)
            }
        case .pixelPocket:
            // Classic retro handheld glowing red power LED + 2 olive indicator pixels.
            HStack(spacing: 3) {
                Rectangle().fill(Color(red: 0.94, green: 0.22, blue: 0.20)).frame(width: 4.5, height: 4.5)
                Rectangle().fill(Color(red: 0.78, green: 0.86, blue: 0.56)).frame(width: 3.5, height: 3.5)
                Rectangle().fill(Color(red: 0.54, green: 0.66, blue: 0.36)).frame(width: 3.5, height: 3.5)
            }
        case .pixelKingdom:
            // 16-bit RPG quest crest bar (gold, emerald, sky diamond, emerald, gold).
            HStack(spacing: 2.5) {
                Rectangle().fill(theme.accent).frame(width: 4, height: 4)
                Rectangle().fill(theme.secondaryAccent).frame(width: 4, height: 4)
                Rectangle().fill(Color(red: 0.36, green: 0.82, blue: 1.0)).frame(width: 4.5, height: 4.5)
                Rectangle().fill(theme.secondaryAccent).frame(width: 4, height: 4)
                Rectangle().fill(theme.accent).frame(width: 4, height: 4)
            }
        case .shadowKnight:
            // Glowing signal-amber stealth cowl visor flanked by gunmetal tabs.
            HStack(spacing: 3) {
                Capsule().fill(theme.secondaryAccent.opacity(0.85)).frame(width: 7, height: 1.6)
                Capsule()
                    .fill(theme.accent)
                    .frame(width: 24, height: 2.4)
                    .shadow(color: theme.accent.opacity(0.85), radius: 3.5)
                Capsule().fill(theme.secondaryAccent.opacity(0.85)).frame(width: 7, height: 1.6)
            }
        case .cyberNeon:
            ZStack {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [theme.accent, theme.secondaryAccent],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: 38, height: 2.5)
                    .shadow(color: theme.accent.opacity(0.80), radius: 3.5)
                Circle().fill(Color.white).frame(width: 2.4, height: 2.4)
            }
        case .roseGold:
            // Art Deco rose-gold filigree bars framing a faceted champagne diamond.
            HStack(spacing: 4) {
                Capsule().fill(theme.secondaryAccent.opacity(0.85)).frame(width: 11, height: 1.2)
                Rectangle()
                    .fill(theme.secondaryAccent)
                    .frame(width: 5.5, height: 5.5)
                    .overlay(Rectangle().fill(Color.white.opacity(0.55)).frame(width: 2.2, height: 2.2))
                    .rotationEffect(.degrees(45))
                Capsule().fill(theme.secondaryAccent.opacity(0.85)).frame(width: 11, height: 1.2)
            }
        case .matcha:
            // Kyoto jade tea leaf charm & tiny gold kintsugi bead.
            HStack(spacing: 3.5) {
                Circle().fill(Color(red: 0.84, green: 0.67, blue: 0.25)).frame(width: 2.6, height: 2.6)
                Image(systemName: "leaf.fill")
                    .font(.system(size: 7.2, weight: .bold))
                    .foregroundStyle(theme.accent)
                Circle().fill(Color(red: 0.84, green: 0.67, blue: 0.25)).frame(width: 2.6, height: 2.6)
            }
        case .enchanted:
            // Glowing golden crescent moon flanked by twin emerald firefly dots.
            HStack(spacing: 4) {
                Circle().fill(theme.accent).frame(width: 2.6, height: 2.6)
                    .shadow(color: theme.accent, radius: 2)
                Image(systemName: "moon.fill")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(theme.secondaryAccent)
                    .shadow(color: theme.secondaryAccent.opacity(0.8), radius: 2.5)
                Circle().fill(theme.accent).frame(width: 2.6, height: 2.6)
                    .shadow(color: theme.accent, radius: 2)
            }
        case .obsidian:
            EmptyView()
        }
    }
}

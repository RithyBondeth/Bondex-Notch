import AppKit
import Combine
import SwiftUI

/// The same orange/green language macOS uses for microphone and camera use,
/// kept as small marks so an active device never makes the notch feel bulky.
struct PrivacyActivityMarks: View {
    let state: PrivacyActivityState

    var body: some View {
        HStack(spacing: 4) {
            if state.cameraActive {
                mark(
                    systemImage: "video.fill",
                    tint: Color(red: 0.25, green: 0.82, blue: 0.48)
                )
            }
            if state.microphoneActive {
                mark(
                    systemImage: "mic.fill",
                    tint: Color(red: 1.0, green: 0.58, blue: 0.16)
                )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Privacy indicator")
        .accessibilityValue(state.accessibilityValue)
    }

    private func mark(systemImage: String, tint: Color) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 8.5, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: 20, height: 20)
            .background(Circle().fill(tint.opacity(0.15)))
            .overlay(Circle().strokeBorder(tint.opacity(0.3), lineWidth: 0.7))
            .shadow(color: tint.opacity(0.22), radius: 4)
    }
}

// MARK: - Offscreen rendering

private struct OffscreenRenderKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while the view tree is being rasterised by `ImageRenderer` rather
    /// than shown on screen.
    var isRenderingOffscreen: Bool {
        get { self[OffscreenRenderKey.self] }
        set { self[OffscreenRenderKey.self] = newValue }
    }
}

/// A scroll container that collapses to a plain stack when rendered offscreen.
///
/// `ImageRenderer` rasterises `ScrollView` as empty, which would make every
/// list widget invisible in the preview tool. On screen this is an ordinary
/// `ScrollView`.
struct ScrollingStack<Content: View>: View {
    var axis: Axis.Set = .vertical
    var spacing: CGFloat = 6
    @ViewBuilder var content: () -> Content

    @Environment(\.isRenderingOffscreen) private var isRenderingOffscreen

    /// The plain stack when it fits, so a short list is only as tall as its
    /// rows and the panel shrinks to match; a scroll view only once it does
    /// not. A `ScrollView` always takes all the height it is offered, which
    /// is what left two clipboard items floating in a list-sized gap.
    var body: some View {
        ViewThatFits(in: axis) {
            // Leading, like the scroll view it stands in for: a short row of
            // shelf tiles should start at the edge, not sit centred.
            stack.frame(maxWidth: .infinity, alignment: .leading)
            overflow
        }
    }

    @ViewBuilder
    private var overflow: some View {
        if isRenderingOffscreen {
            // `Color.clear` takes exactly the space the parent offers and the
            // overlay does not feed its own size back, so an over-long stack
            // is clipped instead of stretching the panel.
            Color.clear
                .overlay(alignment: .topLeading) { stack }
                .clipped()
        } else {
            ScrollView(axis, showsIndicators: false) { stack }
                .scrollBounceBehavior(.basedOnSize)
                .modifier(DynamicScrollEdgeFade(axis: axis == .horizontal ? .horizontal : .vertical))
        }
    }

    @ViewBuilder
    private var stack: some View {
        if axis == .horizontal {
            HStack(spacing: spacing, content: content)
        } else {
            VStack(spacing: spacing, content: content)
        }
    }
}

/// Smoothly fades only the scroll edges where additional items lie beyond the
/// visible viewport, so scrolled rows dissolve cleanly instead of ending in a
/// hard clip line. At rest at the top/leading edge there is no top fade.
private struct DynamicScrollEdgeFade: ViewModifier {
    let axis: Axis
    var length: CGFloat = 14

    @State private var hasLeadingOverflow = false
    @State private var hasTrailingOverflow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct EdgeState: Equatable {
        let leading: Bool
        let trailing: Bool
    }

    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content
                .onScrollGeometryChange(for: EdgeState.self) { geometry in
                    let offset = axis == .vertical ? geometry.contentOffset.y : geometry.contentOffset.x
                    let visible = axis == .vertical ? geometry.containerSize.height : geometry.containerSize.width
                    let total = axis == .vertical ? geometry.contentSize.height : geometry.contentSize.width
                    return EdgeState(
                        leading: offset > 1.5,
                        trailing: offset + visible < total - 1.5
                    )
                } action: { _, next in
                    hasLeadingOverflow = next.leading
                    hasTrailingOverflow = next.trailing
                }
                .mask { maskLayer }
        } else {
            content
        }
    }

    private var maskLayer: some View {
        let isVertical = axis == .vertical
        return Rectangle()
            .fill(.black)
            .overlay(alignment: isVertical ? .top : .leading) {
                edgeGradient(start: true)
                    .opacity(hasLeadingOverflow ? 1 : 0)
            }
            .overlay(alignment: isVertical ? .bottom : .trailing) {
                edgeGradient(start: false)
                    .opacity(hasTrailingOverflow ? 1 : 0)
            }
            .compositingGroup()
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: hasLeadingOverflow)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: hasTrailingOverflow)
    }

    private func edgeGradient(start: Bool) -> some View {
        let isVertical = axis == .vertical
        let from: UnitPoint = isVertical ? (start ? .top : .bottom) : (start ? .leading : .trailing)
        let to: UnitPoint = isVertical ? (start ? .bottom : .top) : (start ? .trailing : .leading)
        return LinearGradient(colors: [.black, .clear], startPoint: from, endPoint: to)
            .frame(width: isVertical ? nil : length, height: isVertical ? length : nil)
            .blendMode(.destinationOut)
    }
}

// MARK: - Measurement

/// Reports a view's width without writing state during layout.
///
/// Setting `@State` from inside a `GeometryReader`'s body — the usual shortcut —
/// mutates the graph in the middle of the layout pass that produced the value,
/// which costs an extra pass every time and reliably produces visible jitter in a
/// view that is also animating. A preference carries the measurement up to the
/// parent after layout has finished instead.
private struct WidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - Marquee

/// Scrolls text horizontally when it does not fit, and stays still when it does.
struct MarqueeText: View {
    let text: String
    var font: Font = .system(size: Theme.TextSize.title, weight: .semibold)
    var speed: Double = 26   // points per second
    /// Caps the width and lets the view hug shorter text instead of filling the
    /// space it is offered. Needed wherever the title sits next to something else
    /// that should stay beside it — the peek strip's equaliser, for one. Leave
    /// `nil` to take all the width available.
    var maxWidth: CGFloat?

    @State private var textWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    /// What the running animation was started for. The scroll is a
    /// `repeatForever` animation, so restarting it when nothing has actually
    /// changed makes the text visibly jump back to the start — which is what
    /// happens on every re-render while the panel is animating.
    @State private var runningKey: String?

    private var overflows: Bool { textWidth > containerWidth + 1 }
    private var gap: CGFloat { 34 }

    /// Identifies a distinct scroll: same text at the same size in the same box
    /// means the animation already on screen is the right one.
    private var animationKey: String {
        "\(text)|\(Int(textWidth.rounded()))|\(Int(containerWidth.rounded()))"
    }

    var body: some View {
        HStack(spacing: gap) {
            content
            if overflows { content }
        }
        .offset(x: offset)
        .modifier(MarqueeWidth(maxWidth: maxWidth, textWidth: textWidth))
        .frame(height: 16)
        .clipped()
        .modifier(EdgeFadeIfOverflowing(isActive: overflows))
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: WidthKey.self, value: proxy.size.width)
            }
        )
        .onPreferenceChange(WidthKey.self) { width in
            containerWidth = width
        }
        .onChange(of: animationKey) { _, _ in syncAnimation() }
        .onAppear { syncAnimation() }
    }

    private var content: some View {
        Text(text)
            .font(font)
            .lineLimit(1)
            .fixedSize()
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .task(id: proxy.size.width) { textWidth = proxy.size.width }
                }
            )
    }

    private func syncAnimation() {
        guard runningKey != animationKey else { return }
        runningKey = animationKey

        guard overflows else {
            withAnimation(.easeOut(duration: 0.15)) { offset = 0 }
            return
        }

        let distance = textWidth + gap
        // Reset without animating, then start the loop, so the text does not
        // slide backwards into position first.
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { offset = 0 }

        withAnimation(
            .linear(duration: distance / speed)
                .delay(1.2)
                .repeatForever(autoreverses: false)
        ) {
            offset = -distance
        }
    }
}

/// Either fills the offered width, or hugs the text up to a cap.
private struct MarqueeWidth: ViewModifier {
    let maxWidth: CGFloat?
    let textWidth: CGFloat

    func body(content: Content) -> some View {
        if let maxWidth {
            // Before the first measurement, claim the full cap; anything narrower
            // would make a long title decide it fits and never scroll.
            let width = textWidth > 0 ? min(textWidth, maxWidth) : maxWidth
            content.frame(width: width, alignment: .leading)
        } else {
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The fade is only correct while the text is actually scrolling; on a title that
/// fits, fading the last few points of a short word looks like a rendering bug.
private struct EdgeFadeIfOverflowing: ViewModifier {
    let isActive: Bool

    func body(content: Content) -> some View {
        if isActive {
            content.edgeFade(10)
        } else {
            content
        }
    }
}

// MARK: - Audio bars

/// Idle animation that reads as "audio is playing" without needing real FFT data,
/// which no public macOS API exposes for another app's output.
///
/// Each bar is one `repeatForever` scale animation rather than a `TimelineView`
/// recomputing heights every frame. That distinction is not cosmetic: this view
/// sits in the peek, which is on screen for as long as anything is playing, and
/// driving it from a timeline measured **~10% CPU continuously** — a timeline tick
/// re-evaluates the body, which re-renders the whole panel. Handing four looping
/// animations to Core Animation instead costs the app nothing between state
/// changes, because the render server interpolates them.
///
/// The bars use durations that share no common multiple, so they drift in and out
/// of phase instead of visibly repeating in lockstep.
struct AudioBars: View {
    var isAnimating: Bool
    var tint: Color
    var barCount: Int = 4

    @Environment(\.isRenderingOffscreen) private var isRenderingOffscreen

    var body: some View {
        if isRenderingOffscreen {
            // `ImageRenderer` cannot rasterise an `NSViewRepresentable`; the
            // preview tool gets a still of the bars instead.
            HStack(alignment: .center, spacing: AudioBarMetrics.spacing) {
                ForEach(0..<barCount, id: \.self) { index in
                    Capsule(style: .continuous)
                        .fill(tint)
                        .frame(
                            width: AudioBarMetrics.barWidth,
                            height: AudioBarMetrics.height * AudioBarMetrics.resting(index)
                        )
                }
            }
            .frame(height: AudioBarMetrics.height)
        } else {
            AudioBarLayers(
                isAnimating: isAnimating
                    && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                tint: tint,
                barCount: barCount
            )
                .frame(
                    width: AudioBarMetrics.width(barCount: barCount),
                    height: AudioBarMetrics.height
                )
        }
    }
}

private enum AudioBarMetrics {
    static let barWidth: CGFloat = 2.5
    static let spacing: CGFloat = 2
    static let height: CGFloat = 14

    /// Durations that share no common multiple, so the bars drift in and out of
    /// phase instead of visibly repeating in lockstep.
    static let durations: [Double] = [0.62, 0.43, 0.51, 0.78]
    static func duration(_ index: Int) -> Double { durations[index % durations.count] }

    private static let restingScales: [CGFloat] = [0.22, 0.40, 0.34, 0.20]
    static func resting(_ index: Int) -> CGFloat { restingScales[index % restingScales.count] }

    /// Center-weighted musical peak envelope so inner bars rise higher than
    /// outer bars, giving a balanced acoustic silhouette.
    static func peak(_ index: Int, count: Int) -> CGFloat {
        guard count > 1 else { return 1.0 }
        let center = Double(count - 1) / 2.0
        let normalizedDistance = abs(Double(index) - center) / max(center, 1.0)
        return CGFloat(0.74 + 0.26 * (1.0 - normalizedDistance * normalizedDistance))
    }

    static func width(barCount: Int) -> CGFloat {
        CGFloat(barCount) * barWidth + CGFloat(max(barCount - 1, 0)) * spacing
    }
}

/// The bars as detached Core Animation layers.
///
/// Every SwiftUI expression of this — a `TimelineView` recomputing heights, or a
/// `repeatForever` `scaleEffect` — keeps the animation on the display cycle,
/// re-entering the transaction machinery every frame. Measured on the running
/// app, either cost **5–10% CPU continuously**, and the peek is on screen for as
/// long as anything is playing. A `CABasicAnimation` installed on a layer is
/// interpolated by the render server instead: once added, the app does no work
/// per frame at all.
private struct AudioBarLayers: NSViewRepresentable {
    var isAnimating: Bool
    var tint: Color
    var barCount: Int

    func makeNSView(context: Context) -> AudioBarView {
        AudioBarView(barCount: barCount)
    }

    func updateNSView(_ view: AudioBarView, context: Context) {
        view.update(tint: NSColor(tint), isAnimating: isAnimating)
    }

    static func dismantleNSView(_ view: AudioBarView, coordinator: ()) {
        view.tearDown()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: AudioBarView, context: Context)
    -> CGSize? {
        CGSize(
            width: AudioBarMetrics.width(barCount: barCount),
            height: AudioBarMetrics.height
        )
    }
}

final class AudioBarView: NSView {

    private var bars: [CALayer] = []
    private var wantsAnimating = false
    private var isRunningLayers = false
    private var tint: NSColor = .white
    private var occlusionCancellable: AnyCancellable?

    init(barCount: Int) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false

        for index in 0..<barCount {
            let bar = CALayer()
            bar.cornerRadius = AudioBarMetrics.barWidth / 2
            bar.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            bar.setValue(AudioBarMetrics.resting(index), forKeyPath: "transform.scale.y")
            layer?.addSublayer(bar)
            bars.append(bar)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func tearDown() {
        occlusionCancellable?.cancel()
        occlusionCancellable = nil
        wantsAnimating = false
        if isRunningLayers {
            isRunningLayers = false
            stop()
        }
    }

    override var intrinsicContentSize: NSSize {
        NSSize(
            width: AudioBarMetrics.width(barCount: bars.count),
            height: AudioBarMetrics.height
        )
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        occlusionCancellable?.cancel()
        occlusionCancellable = nil
        if let window {
            occlusionCancellable = NotificationCenter.default
                .publisher(for: NSWindow.didChangeOcclusionStateNotification, object: window)
                .sink { [weak self] _ in
                    self?.syncAnimationState()
                }
        }
        syncAnimationState()
    }

    override func viewDidHide() {
        super.viewDidHide()
        syncAnimationState()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        syncAnimationState()
    }

    override func layout() {
        super.layout()
        // Layout is not an animation; without this the bars would slide into
        // position whenever the panel resizes around them.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bar) in bars.enumerated() {
            bar.bounds = CGRect(
                x: 0, y: 0,
                width: AudioBarMetrics.barWidth,
                height: AudioBarMetrics.height
            )
            bar.position = CGPoint(
                x: CGFloat(index) * (AudioBarMetrics.barWidth + AudioBarMetrics.spacing)
                    + AudioBarMetrics.barWidth / 2,
                y: bounds.midY
            )
        }
        CATransaction.commit()
    }

    func update(tint newTint: NSColor, isAnimating playing: Bool) {
        if newTint != tint {
            tint = newTint
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            bars.forEach { $0.backgroundColor = newTint.cgColor }
            CATransaction.commit()
        }

        wantsAnimating = playing
        syncAnimationState()
    }

    private var isWindowExposed: Bool {
        guard !isHiddenOrHasHiddenAncestor, let window else { return false }
        return window.isVisible && window.occlusionState.contains(.visible)
    }

    private func syncAnimationState() {
        let shouldRun = wantsAnimating && isWindowExposed
        guard shouldRun != isRunningLayers else { return }
        isRunningLayers = shouldRun
        shouldRun ? start() : stop()
    }

    private func start() {
        for (index, bar) in bars.enumerated() {
            let resting = AudioBarMetrics.resting(index)
            let peak = AudioBarMetrics.peak(index, count: bars.count)

            let pulse = CABasicAnimation(keyPath: "transform.scale.y")
            pulse.fromValue = resting
            pulse.toValue = peak
            pulse.duration = AudioBarMetrics.duration(index)
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

            bar.setValue(resting, forKeyPath: "transform.scale.y")
            bar.add(pulse, forKey: "pulse")
        }
    }

    private func stop() {
        for (index, bar) in bars.enumerated() {
            bar.removeAnimation(forKey: "pulse")
            // Settle flat rather than freezing mid-bounce at whatever height the
            // loop happened to have reached.
            let settle = CABasicAnimation(keyPath: "transform.scale.y")
            settle.duration = 0.18
            settle.timingFunction = CAMediaTimingFunction(name: .easeOut)
            bar.add(settle, forKey: "settle")
            bar.setValue(AudioBarMetrics.resting(index), forKeyPath: "transform.scale.y")
        }
    }
}

// MARK: - Meters

/// Thin capsule or themed segmented energy meter with luminous gradient fill.
struct MeterBar: View {
    @Environment(\.notchTheme) private var theme
    var value: Double        // 0...1
    var tint: Color
    var height: CGFloat = 4

    var body: some View {
        let clamped = min(max(value, 0), 1)
        GeometryReader { proxy in
            switch theme.meterStyle {
            case .segmentedHUD:
                let segments = max(Int(proxy.size.width / 10), 8)
                let filled = Int((Double(segments) * clamped).rounded(.up))
                HStack(spacing: 2) {
                    ForEach(0..<segments, id: \.self) { index in
                        let isLit = clamped > 0 && index < filled
                        RoundedRectangle(cornerRadius: 1, style: .continuous)
                            .fill(isLit ? AnyShapeStyle(tint) : AnyShapeStyle(theme.trackFill))
                            .shadow(color: isLit ? tint.opacity(0.45) : .clear, radius: 2)
                    }
                }
            case .dualNeon:
                ZStack(alignment: .leading) {
                    Capsule().fill(theme.trackFill)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [theme.accent, theme.secondaryAccent],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(proxy.size.width * clamped, clamped > 0 ? 3 : 0))
                        .shadow(color: theme.secondaryAccent.opacity(clamped > 0 ? 0.55 : 0), radius: 4)
                }
            case .royalShimmer:
                ZStack(alignment: .leading) {
                    Capsule().fill(theme.trackFill)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [tint, theme.secondaryAccent],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(proxy.size.width * clamped, clamped > 0 ? 3 : 0))
                        .shadow(color: tint.opacity(clamped > 0 ? 0.32 : 0), radius: 3)
                }
            case .pixelBlocks:
                let blockCount = max(Int(proxy.size.width / 8), 8)
                let filled = Int((Double(blockCount) * clamped).rounded(.up))
                HStack(spacing: 2) {
                    ForEach(0..<blockCount, id: \.self) { index in
                        let isLit = clamped > 0 && index < filled
                        let blockColor = index == filled - 1 ? theme.secondaryAccent : tint
                        ZStack(alignment: .top) {
                            Rectangle()
                                .fill(isLit ? blockColor : theme.trackFill)
                            if isLit {
                                Rectangle()
                                    .fill(Color.white.opacity(0.45))
                                    .frame(height: max(height * 0.34, 1))
                            }
                        }
                        .shadow(color: isLit ? blockColor.opacity(0.45) : .clear, radius: 1.5)
                    }
                }
            case .smooth:
                ZStack(alignment: .leading) {
                    Capsule().fill(theme.trackFill)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.75), tint],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(proxy.size.width * clamped, clamped > 0 ? 3 : 0))
                        .shadow(color: tint.opacity(clamped > 0 ? 0.28 : 0), radius: 3)
                }
            }
        }
        .frame(height: height)
    }
}

/// Circular gauge for CPU/memory/focus with subtle luminous sweep gradient.
struct ProgressRing: View {
    @Environment(\.notchTheme) private var theme
    var value: Double
    var tint: Color
    var lineWidth: CGFloat = 4

    var body: some View {
        let clamped = min(max(value, 0), 1)
        ZStack {
            Circle().stroke(theme.trackFill, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [tint.opacity(0.62), tint]),
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360 * max(clamped, 0.05))
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: tint.opacity(clamped > 0.01 ? 0.30 : 0), radius: 4)
        }
    }
}

/// Smooth compact rolling sparkline with translucent vertical gradient fill
/// and a luminous current-value endpoint dot.
struct SparklineView: View {
    var values: [Double]
    var tint: Color
    /// Optional fixed upper bound (e.g. `1.0` for 0–100% metrics). When nil,
    /// scales dynamically to the sample peak with a minimum floor.
    var maxValue: Double? = 1.0
    var dynamicFloor: Double = 1.0

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let points = normalizedPoints(width: width, height: height)

            ZStack {
                if points.count >= 2 {
                    areaPath(points: points, height: height)
                        .fill(
                            LinearGradient(
                                stops: [
                                    .init(color: tint.opacity(0.32), location: 0),
                                    .init(color: tint.opacity(0.06), location: 0.78),
                                    .init(color: .clear, location: 1)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    linePath(points: points)
                        .stroke(
                            LinearGradient(
                                colors: [tint.opacity(0.42), tint],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round)
                        )
                        .shadow(color: tint.opacity(0.35), radius: 2.5)

                    if let last = points.last {
                        Circle()
                            .fill(tint)
                            .frame(width: 3.5, height: 3.5)
                            .shadow(color: tint.opacity(0.75), radius: 3)
                            .position(last)
                    }
                } else {
                    // Quiet baseline until at least two samples arrive.
                    Path { path in
                        let y = height * 0.75
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: width, y: y))
                    }
                    .stroke(tint.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [2, 2.5]))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func normalizedPoints(width: CGFloat, height: CGFloat) -> [CGPoint] {
        guard values.count >= 2, width > 0, height > 0 else { return [] }
        let peak = maxValue ?? max(values.max() ?? 0, dynamicFloor)
        let denom = max(peak, 0.0001)
        let topPad: CGFloat = 2.5
        let bottomPad: CGFloat = 1.5
        let usableHeight = max(height - topPad - bottomPad, 1)
        let step = width / CGFloat(values.count - 1)

        return values.enumerated().map { index, raw in
            let clamped = min(max(raw / denom, 0), 1)
            return CGPoint(
                x: CGFloat(index) * step,
                y: topPad + usableHeight * (1 - CGFloat(clamped))
            )
        }
    }

    private func linePath(points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for index in 1..<points.count {
            let prev = points[index - 1]
            let curr = points[index]
            let midX = (prev.x + curr.x) / 2
            path.addCurve(
                to: curr,
                control1: CGPoint(x: midX, y: prev.y),
                control2: CGPoint(x: midX, y: curr.y)
            )
        }
        return path
    }

    private func areaPath(points: [CGPoint], height: CGFloat) -> Path {
        var path = linePath(points: points)
        guard let first = points.first, let last = points.last else { return path }
        path.addLine(to: CGPoint(x: last.x, y: height))
        path.addLine(to: CGPoint(x: first.x, y: height))
        path.closeSubpath()
        return path
    }
}

/// Atmospheric blurred album-art backdrop layered inside media cards beneath
/// a dark readability scrim, giving Music and Home cards genuine depth while
/// keeping white typography crisp and accessible.
struct MediaCardBackdrop: View {
    @Environment(\.notchTheme) private var theme
    var artwork: NSImage?
    var tint: Color

    var body: some View {
        let shape = NotchCardShape(style: theme.cardStyle)
        GeometryReader { proxy in
            ZStack {
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: theme.cardRaisedColor.opacity(theme.isLightSurface ? 0.96 : 0.86), location: 0),
                            .init(color: theme.cardElevatedColor.opacity(theme.isLightSurface ? 0.94 : 0.96), location: 0.50),
                            .init(color: theme.cardFloorColor.opacity(theme.isLightSurface ? 0.92 : 0.98), location: 1)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

                if let artwork, !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
                    Image(nsImage: artwork)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: proxy.size.width * 1.15, height: proxy.size.height * 1.15)
                        .blur(radius: 30)
                        .saturation(theme.isLightSurface ? 1.1 : 1.35)
                        .opacity(theme.isLightSurface ? 0.14 : 0.28)
                        .clipShape(shape)

                    // Readability scrim tuned to theme polarity: luminous frosted
                    // milk scrim on bright/pastel themes, deep dark scrim on dark themes.
                    if theme.isLightSurface {
                        shape.fill(
                            LinearGradient(
                                stops: [
                                    .init(color: theme.cardRaisedColor.opacity(0.45), location: 0),
                                    .init(color: theme.cardRaisedColor.opacity(0.76), location: 0.52),
                                    .init(color: theme.cardElevatedColor.opacity(0.86), location: 1)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    } else {
                        shape.fill(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.black.opacity(0.24), location: 0),
                                    .init(color: Color.black.opacity(0.52), location: 0.52),
                                    .init(color: Color.black.opacity(0.68), location: 1)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    }
                }

                shape.fill(
                    RadialGradient(
                        stops: [
                            .init(color: (theme.style == .obsidian ? tint : theme.accent).opacity(theme.isLightSurface ? 0.14 : 0.20), location: 0),
                            .init(color: theme.secondaryAccent.opacity(theme.isLightSurface ? 0.06 : 0.06), location: 0.52),
                            .init(color: .clear, location: 1)
                        ],
                        center: UnitPoint(x: 0.12, y: 0.18),
                        startRadius: 4,
                        endRadius: 240
                    )
                )

                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(theme.isLightSurface ? 0.60 : 0.06), location: 0),
                            .init(color: .clear, location: 0.30)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipShape(shape)
        }
        .allowsHitTesting(false)
    }
}

extension View {
    /// Media card treatment with a masked, softly blurred album-art backdrop
    /// and theme-matched architectural card geometry & rim lighting.
    func notchMediaCard(padding: CGFloat = 11, artwork: NSImage?, tint: Color) -> some View {
        modifier(NotchMediaCardModifier(padding: padding, artwork: artwork, tint: tint))
    }
}

private struct NotchMediaCardModifier: ViewModifier {
    @Environment(\.notchTheme) private var theme
    let padding: CGFloat
    let artwork: NSImage?
    let tint: Color

    func body(content: Content) -> some View {
        let rimAccent = theme.style == .obsidian ? tint : theme.accent
        content
            .padding(padding)
            .background(MediaCardBackdrop(artwork: artwork, tint: tint))
            .overlay {
                NotchCardBorderChrome(theme: theme, tint: rimAccent)
                    .allowsHitTesting(false)
            }
            .shadow(color: theme.cardShadowColor, radius: 11, y: 4)
    }
}

// MARK: - Artwork

/// Album art with a graceful placeholder — artwork is frequently missing for
/// streamed or locally imported tracks.
struct ArtworkView: View {
    var image: NSImage?
    var cornerRadius: CGFloat = 8
    var tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                } else {
                    LinearGradient(
                        colors: [tint.opacity(0.55), tint.opacity(0.18)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            // `ZStack` is a real layout boundary. A transparent `Group` passes
            // modifiers through to its child, which lets some remotely decoded
            // wide images paint outside the size proposed by the parent.
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.24), Color.white.opacity(0.08)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.9
                    )
            )
        }
    }
}

// MARK: - Controls

/// Borderless icon button tuned for the panel: no focus ring, no blue tint,
/// tactile hover lift, smooth SF Symbol transitions, and spring press physics.
struct NotchButton: View {
    let systemImage: String
    var size: CGFloat = 13
    var isProminent = false
    var tint: Color = Theme.primaryText
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.notchTheme) private var theme
    @State private var isHovering = false
    @FocusState private var isFocused: Bool

    var body: some View {
        let isPixel = theme.cardStyle == .pixelBlock
        let isTactical = theme.cardStyle == .chamferedHUD || theme.cardStyle == .tactical || theme.cardStyle == .cyberCut
        let isRoyal = theme.cardStyle == .royalGem || theme.cardStyle == .editorialLuxury
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(
                    isProminent
                        ? theme.prominentForeground
                        : (isHovering ? Theme.primaryText : tint)
                )
                .frame(width: size + 15, height: size + 15)
                .background {
                    if isPixel {
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .fill(
                                isProminent
                                    ? AnyShapeStyle(tint)
                                    : AnyShapeStyle(isHovering ? theme.controlFillHover : theme.controlFill)
                            )
                    } else if isTactical {
                        NotchCardShape(style: .chamferedHUD)
                            .fill(
                                isProminent
                                    ? AnyShapeStyle(
                                        LinearGradient(
                                            colors: [tint.opacity(0.98), tint.opacity(0.84)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    : AnyShapeStyle(isHovering ? theme.controlFillHover : theme.controlFill)
                            )
                    } else if isProminent {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [tint.opacity(0.95), tint],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .brightness(isHovering ? 0.06 : 0)
                    } else {
                        Circle().fill(isHovering ? theme.controlFillHover : theme.controlFill)
                    }
                }
                .overlay {
                    if isPixel {
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .stroke(
                                isFocused
                                    ? theme.accent
                                    : (isProminent ? theme.secondaryAccent : theme.accent.opacity(isHovering ? 0.85 : 0.45)),
                                lineWidth: isFocused ? 2 : 1.35
                            )
                    } else if isTactical {
                        NotchCardShape(style: .chamferedHUD)
                            .stroke(
                                LinearGradient(
                                    colors: isFocused
                                        ? [theme.accent, theme.accent]
                                        : (isProminent
                                            ? [Color.white.opacity(0.65), theme.secondaryAccent.opacity(0.85)]
                                            : [theme.secondaryAccent.opacity(isHovering ? 0.85 : 0.48), theme.accent.opacity(isHovering ? 0.72 : 0.34)]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: isFocused ? 2 : 1.05
                            )
                    } else if isRoyal {
                        ZStack {
                            Circle().stroke(
                                LinearGradient(
                                    colors: isFocused
                                        ? [theme.accent, theme.accent]
                                        : [Color.white.opacity(0.92), theme.secondaryAccent.opacity(isProminent ? 0.85 : 0.62)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: isFocused ? 2 : 1.05
                            )
                            if isProminent {
                                Circle()
                                    .inset(by: 2.2)
                                    .stroke(Color.white.opacity(0.45), lineWidth: 0.6)
                            }
                        }
                    } else {
                        Circle().stroke(
                            isFocused
                                ? theme.accent.opacity(0.9)
                                : (isProminent
                                    ? Color.white.opacity(theme.isLightSurface ? 0.45 : 0.24)
                                    : (isHovering ? theme.secondaryAccent.opacity(0.45) : theme.controlStroke)),
                            lineWidth: isFocused ? 2 : 0.8
                        )
                    }
                }
                .shadow(
                    color: isProminent ? tint.opacity(isHovering ? 0.36 : 0.24) : .clear,
                    radius: isHovering ? 9 : 6,
                    y: isHovering ? 2 : 1
                )
                .scaleEffect(!reduceMotion && isHovering ? 1.05 : 1)
                .contentShape(Rectangle())
                .animation(Motion.hover, value: isHovering)
        }
        .buttonStyle(NotchPressButtonStyle())
        .focused($isFocused)
        .onHover { isHovering = $0 }
    }
}

/// Press feedback via `ButtonStyle` rather than a simultaneous `DragGesture`,
/// so buttons inside scroll views or draggable shelf tiles never get stuck
/// pressed when a gesture cancels or starts scrolling.
struct NotchPressButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.9
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(
                reduceMotion ? .linear(duration: 0.08) : Motion.interactive,
                value: configuration.isPressed
            )
    }
}

/// Subtle tactile spring press for larger tiles, chips, and clickable rows.
struct NotchTileButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .animation(
                reduceMotion ? .linear(duration: 0.08) : Motion.interactive,
                value: configuration.isPressed
            )
    }
}

/// Empty-state block reused by every widget.
struct EmptyStateView: View {
    let systemImage: String
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(Theme.tertiaryText)
            Text(title)
                .font(.system(size: Theme.TextSize.title, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: Theme.TextSize.footnote))
                    .foregroundStyle(Theme.tertiaryText)
                    .multilineTextAlignment(.center)
            }
        }
        // Width only. Claiming infinite *height* would make every tab that shows
        // an empty state measure as tall as the panel could possibly be, which is
        // exactly the dead space the measured height exists to remove. Tabs with a
        // fixed widget area centre this themselves.
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }
}

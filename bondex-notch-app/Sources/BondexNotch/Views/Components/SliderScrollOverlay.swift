import AppKit
import SwiftUI

/// Pure scroll-to-adjust interpreter for inline horizontal level rails
/// (volume, brightness, etc.).
///
/// Scrolling up or right raises the level regardless of natural-scrolling
/// polarity. Discrete mouse wheels move in predictable steps (5%), while
/// continuous trackpad gestures map finger travel smoothly across the range.
/// Momentum tail events from a trackpad flick are swallowed so they never
/// bleed through into a surrounding scroll view or accidentally close the panel.
struct SliderScrollInterpreter: Equatable, Sendable {

    enum Phase: Equatable, Sendable {
        case none
        case began
        case changed
        case ended
        case momentum
    }

    enum Outcome: Equatable, Sendable {
        case pass
        case hold
        case update(Double)
    }

    static let wheelStep: Double = 0.05
    /// 200pt of trackpad travel spans 0...1.
    static let preciseScale: Double = 0.005
    static let liftGap: TimeInterval = 0.35

    private var activeValue: Double?
    private var tailOutcome: Outcome?
    private var tailTimestamp: TimeInterval?

    static func deltaStep(
        dx: Double,
        dy: Double,
        isPrecise: Bool,
        inverted: Bool
    ) -> Double {
        let up = dy * (inverted ? -1.0 : 1.0)
        let right = dx * (inverted ? 1.0 : -1.0)
        let dominant = abs(dx) > abs(dy) ? right : up
        guard dominant.isFinite, dominant != 0 else { return 0 }
        if isPrecise {
            return dominant * preciseScale
        }
        return dominant > 0 ? wheelStep : -wheelStep
    }

    mutating func reset() {
        self = Self()
    }

    mutating func handle(
        phase: Phase,
        dx: Double,
        dy: Double,
        isPrecise: Bool,
        inverted: Bool,
        timestamp: TimeInterval,
        current: Double,
        range: ClosedRange<Double> = 0...1
    ) -> Outcome {
        guard timestamp.isFinite, dx.isFinite, dy.isFinite else {
            reset()
            return .pass
        }

        switch phase {
        case .began:
            activeValue = current
            tailOutcome = nil
            tailTimestamp = nil
        case .changed:
            guard activeValue != nil else { return .pass }
        case .momentum where activeValue == nil:
            return tailOutcome ?? .pass
        case .ended, .momentum:
            let outcome: Outcome = activeValue != nil ? .hold : .pass
            if activeValue != nil {
                tailOutcome = outcome
                tailTimestamp = timestamp
            }
            activeValue = nil
            return outcome
        case .none:
            if isPrecise,
               let tailOutcome,
               let tailTimestamp,
               timestamp >= tailTimestamp,
               timestamp - tailTimestamp <= Self.liftGap {
                return tailOutcome
            }
            tailOutcome = nil
            tailTimestamp = nil
        }

        let span = range.upperBound - range.lowerBound
        let step = Self.deltaStep(dx: dx, dy: dy, isPrecise: isPrecise, inverted: inverted)
        guard span.isFinite, span > 0, step != 0 else { return .hold }

        let base = (activeValue ?? current).isFinite ? (activeValue ?? current) : range.lowerBound
        let next = min(range.upperBound, max(range.lowerBound, base + step * span))
        if activeValue != nil {
            activeValue = next
        }
        return .update(next)
    }
}

/// Transparent AppKit scroll-wheel capture overlay for SwiftUI level sliders.
///
/// Installed on top of a slider rail (with `hitTest` passing clicks/drags
/// through cleanly to SwiftUI while intercepting scroll-wheel events over the
/// rail), so both dragging and two-finger/wheel scrolling adjust volume and
/// brightness seamlessly.
struct SliderScrollOverlay: NSViewRepresentable {
    var value: Double
    var range: ClosedRange<Double> = 0...1
    var isEnabled: Bool = true
    var onScrollValue: (Double) -> Void
    var onScrollingChanged: ((Bool) -> Void)? = nil

    func makeNSView(context: Context) -> SliderScrollCaptureView {
        SliderScrollCaptureView()
    }

    func updateNSView(_ view: SliderScrollCaptureView, context: Context) {
        view.currentValue = value
        view.valueRange = range
        view.isScrollEnabled = isEnabled
        view.onScrollValue = onScrollValue
        view.onScrollingChanged = onScrollingChanged
    }

    static func dismantleNSView(_ view: SliderScrollCaptureView, coordinator: ()) {
        view.tearDown()
    }
}

final class SliderScrollCaptureView: NSView {
    var currentValue: Double = 0.5
    var valueRange: ClosedRange<Double> = 0...1
    var isScrollEnabled = true
    var onScrollValue: ((Double) -> Void)?
    var onScrollingChanged: ((Bool) -> Void)?

    private var interpreter = SliderScrollInterpreter()
    private var localMonitor: Any?
    private var isScrolling = false
    private var wheelIdleWork: DispatchWorkItem?

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Never block clicks or drags from reaching the SwiftUI slider beneath.
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            installMonitorIfNeeded()
        } else {
            tearDown()
        }
    }

    func tearDown() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        wheelIdleWork?.cancel()
        wheelIdleWork = nil
        if isScrolling {
            isScrolling = false
            onScrollingChanged?(false)
        }
        interpreter.reset()
    }

    private func installMonitorIfNeeded() {
        guard localMonitor == nil else { return }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            return self.handleScroll(event)
        }
    }

    private func handleScroll(_ event: NSEvent) -> NSEvent? {
        guard isScrollEnabled,
              let window,
              event.window === window,
              !isHiddenOrHasHiddenAncestor else {
            return event
        }

        let pointInView = convert(event.locationInWindow, from: nil)
        // Expand vertical hit cushion slightly so scrolling near a slim rail feels effortless.
        let cushion = bounds.insetBy(dx: -4, dy: -6)
        guard cushion.contains(pointInView) else {
            return event
        }

        let phase: SliderScrollInterpreter.Phase
        if !event.momentumPhase.isEmpty {
            phase = .momentum
        } else if event.phase.contains(.began) {
            phase = .began
        } else if event.phase.contains(.changed) {
            phase = .changed
        } else if !event.phase.intersection([.ended, .cancelled]).isEmpty {
            phase = .ended
        } else {
            phase = .none
        }

        let outcome = interpreter.handle(
            phase: phase,
            dx: event.scrollingDeltaX,
            dy: event.scrollingDeltaY,
            isPrecise: event.hasPreciseScrollingDeltas,
            inverted: event.isDirectionInvertedFromDevice,
            timestamp: event.timestamp,
            current: currentValue,
            range: valueRange
        )

        switch outcome {
        case .pass:
            endScrollingIfNeeded()
            return event
        case .hold:
            if phase == .ended || phase == .momentum {
                endScrollingIfNeeded()
            }
            return nil
        case let .update(next):
            beginScrolling()
            scheduleWheelIdleEnd(for: phase)
            currentValue = next
            onScrollValue?(next)
            return nil
        }
    }

    private func beginScrolling() {
        wheelIdleWork?.cancel()
        wheelIdleWork = nil
        guard !isScrolling else { return }
        isScrolling = true
        onScrollingChanged?(true)
    }

    private func scheduleWheelIdleEnd(for phase: SliderScrollInterpreter.Phase) {
        guard phase == .none else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.endScrollingIfNeeded()
        }
        wheelIdleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    private func endScrollingIfNeeded() {
        wheelIdleWork?.cancel()
        wheelIdleWork = nil
        guard isScrolling else { return }
        isScrolling = false
        onScrollingChanged?(false)
    }
}

import AppKit
import Foundation

/// Pure state machine that turns trackpad and mouse-wheel scroll events over
/// the notch panel into crisp, one-shot panel actions.
///
/// Design rules:
/// - At most one action fires per physical gesture sequence, preventing a
///   single swipe from skipping multiple tabs or bouncing open and shut.
/// - Axis intent is locked only after a small travel threshold so diagonal
///   finger landings do not trigger accidental gestures.
/// - Quick flicks can complete via momentum for open/close, never for track
///   skips or tab changes.
struct NotchGestureInterpreter: Equatable, Sendable {

    enum Action: Equatable, Sendable {
        case expand
        case collapse
        case nextTab
        case previousTab
        case nextTrack
        case previousTrack
    }

    private enum Axis: Equatable, Sendable {
        case horizontal
        case vertical
    }

    private struct Session: Equatable, Sendable {
        let allowVertical: Bool
        let allowHorizontal: Bool
        let horizontalTargetsMedia: Bool
        let isExpanded: Bool
    }

    private var session: Session?
    private var axis: Axis?
    private var pendingX: Double = 0
    private var pendingY: Double = 0
    private var travel: Double = 0
    private var didFire = false
    private var awaitingMomentum = false
    private var lastEventTime: TimeInterval?

    static let axisLockDistance: Double = 5.0
    static let verticalThreshold: Double = 18.0
    static let horizontalThreshold: Double = 42.0
    static let phaselessTimeout: TimeInterval = 0.35

    /// Normalizes a raw AppKit scroll delta into consistent screen-motion
    /// points (positive `y` = downward drag/swipe, positive `x` = rightward).
    static func normalizedDelta(_ raw: Double, isPrecise: Bool, inverted: Bool) -> Double {
        guard raw.isFinite else { return 0 }
        let direction = inverted ? 1.0 : -1.0
        let scale = isPrecise ? 1.0 : 22.0
        return raw * direction * scale
    }

    /// Inspects the AppKit responder hierarchy under the pointer so gestures
    /// never steal scrolling from a scrollable list or interactive slider/input.
    @MainActor
    static func hitContext(for view: NSView?) -> (inScrollView: Bool, inTextOrControl: Bool) {
        var inScroll = false
        var inControl = false
        var current = view
        while let node = current {
            if node is NSScrollView { inScroll = true }
            if node is NSTextView || node is NSTextField || node is NSSlider {
                inControl = true
            }
            current = node.superview
        }
        return (inScroll, inControl)
    }

    mutating func reset() {
        self = Self()
    }

    mutating func process(
        deltaX: Double,
        deltaY: Double,
        timestamp: TimeInterval,
        began: Bool,
        ended: Bool,
        isMomentum: Bool,
        isPrecise: Bool,
        hasPhase: Bool,
        allowVertical: Bool,
        allowHorizontal: Bool,
        horizontalTargetsMedia: Bool = false,
        isExpanded: Bool
    ) -> Action? {
        guard timestamp.isFinite, deltaX.isFinite, deltaY.isFinite else {
            reset()
            return nil
        }

        // Trackpads occasionally emit a single phaseless sample right between
        // finger-lift and momentum start; treat it as part of the same flick.
        let bridgeSample = awaitingMomentum
            && !isMomentum
            && !hasPhase
            && isPrecise
            && lastEventTime.map { timestamp >= $0 && timestamp - $0 <= Self.phaselessTimeout } == true

        if isMomentum || bridgeSample {
            guard awaitingMomentum, !didFire, let session,
                  let last = lastEventTime,
                  timestamp >= last, timestamp - last <= Self.phaselessTimeout,
                  abs(deltaY) >= abs(deltaX) * 1.4 else {
                reset()
                return nil
            }
            lastEventTime = timestamp
            travel += deltaY
            return verticalAction(isExpanded: session.isExpanded)
        }

        if ended {
            awaitingMomentum = session != nil && axis == .vertical && !didFire
            if awaitingMomentum {
                lastEventTime = timestamp
            } else {
                reset()
            }
            return nil
        }

        if awaitingMomentum {
            reset()
        }

        if hasPhase {
            if began {
                reset()
                session = Session(
                    allowVertical: allowVertical,
                    allowHorizontal: allowHorizontal,
                    horizontalTargetsMedia: horizontalTargetsMedia,
                    isExpanded: isExpanded
                )
            }
            guard session != nil else { return nil }
            if let last = lastEventTime, timestamp < last {
                reset()
                return nil
            }
        } else if session != nil
                    || began
                    || lastEventTime.map({ timestamp < $0 || timestamp - $0 > Self.phaselessTimeout }) == true {
            reset()
        }

        lastEventTime = timestamp
        guard !didFire else { return nil }

        let canVertical = session?.allowVertical ?? allowVertical
        let canHorizontal = session?.allowHorizontal ?? allowHorizontal
        let targetsMedia = session?.horizontalTargetsMedia ?? horizontalTargetsMedia
        let expandedAtStart = session?.isExpanded ?? isExpanded

        if axis == nil {
            pendingX += deltaX
            pendingY += deltaY
            if isPrecise, canHorizontal,
               abs(pendingX) >= Self.axisLockDistance,
               abs(pendingX) >= abs(pendingY) * 1.5 {
                axis = .horizontal
                travel = pendingX
            } else if canVertical,
                      abs(pendingY) >= Self.axisLockDistance,
                      abs(pendingY) >= abs(pendingX) * 1.5 {
                axis = .vertical
                travel = pendingY
            } else {
                return nil
            }
        } else {
            travel += (axis == .horizontal) ? deltaX : deltaY
        }

        switch axis {
        case .vertical where canVertical:
            return verticalAction(isExpanded: expandedAtStart)
        case .horizontal where canHorizontal:
            guard abs(travel) >= Self.horizontalThreshold else { return nil }
            didFire = true
            // Swiping fingers left advances to the next tab/track, matching macOS Spaces.
            if targetsMedia {
                return travel < 0 ? .nextTrack : .previousTrack
            }
            return travel < 0 ? .nextTab : .previousTab
        default:
            return nil
        }
    }

    private mutating func verticalAction(isExpanded: Bool) -> Action? {
        guard abs(travel) >= Self.verticalThreshold else { return nil }
        didFire = true
        if travel > 0, !isExpanded { return .expand }
        if travel < 0, isExpanded { return .collapse }
        return nil
    }
}

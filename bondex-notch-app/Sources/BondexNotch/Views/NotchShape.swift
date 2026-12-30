import SwiftUI

/// The panel silhouette: either flush with the top edge of the display using
/// smooth continuous cubic Bézier fillets and superellipse bottom corners, or
/// a sculpted Dynamic Island floating capsule for non-notched displays.
///
/// In attached mode, the top fillets are drawn *outside* the body, so the
/// visible body spans `rect.width - 2 * flareRadius`. In floating capsule mode,
/// the capsule fills `rect` cleanly with continuous rounded corners.
struct NotchShape: Shape {

    var flareRadius: CGFloat
    var bottomRadius: CGFloat
    var isFloatingCapsule: Bool = false

    /// Lets both radii interpolate smoothly while the panel springs open.
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(flareRadius, bottomRadius) }
        set {
            flareRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > 0 else { return Path() }

        if isFloatingCapsule {
            let corner = min(bottomRadius, rect.width / 2, rect.height / 2)
            return Path(roundedRect: rect, cornerRadius: max(corner, 0), style: .continuous)
        }

        // Clamp so short peek strips or large user radii never backtrack or
        // produce self-intersecting curves.
        let flare = min(max(flareRadius, 0), rect.width / 2, rect.height * 0.48)
        let bodyHalfWidth = max(rect.width / 2 - flare, 0)
        let verticalBudget = max(rect.height - flare, 0)
        let bottom = min(max(bottomRadius, 0), verticalBudget, bodyHalfWidth)

        // Organic G2-feel cubic control handle tension: eases curvature into
        // the straight walls instead of jumping abruptly like a quadratic arc.
        let filletTension: CGFloat = 0.60
        let cornerTension: CGFloat = 0.64

        // Extend the corner shoulder subtly when space allows so bottom corners
        // match Apple's continuous squircle profile.
        let cornerLeadY = min(bottom * 1.08, verticalBudget)
        let cornerLeadX = min(bottom * 1.08, bodyHalfWidth)

        let leftX = rect.minX + flare
        let rightX = rect.maxX - flare

        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))

        // Top-left concave fillet, sweeping smoothly down from the bezel.
        if flare > 0 {
            path.addCurve(
                to: CGPoint(x: leftX, y: rect.minY + flare),
                control1: CGPoint(x: rect.minX + flare * filletTension, y: rect.minY),
                control2: CGPoint(x: leftX, y: rect.minY + flare * (1 - filletTension))
            )
        }

        // Left wall.
        path.addLine(to: CGPoint(x: leftX, y: rect.maxY - cornerLeadY))

        // Bottom-left continuous corner.
        if cornerLeadX > 0 && cornerLeadY > 0 {
            path.addCurve(
                to: CGPoint(x: leftX + cornerLeadX, y: rect.maxY),
                control1: CGPoint(x: leftX, y: rect.maxY - cornerLeadY * (1 - cornerTension)),
                control2: CGPoint(x: leftX + cornerLeadX * (1 - cornerTension), y: rect.maxY)
            )
        }

        // Bottom edge.
        path.addLine(to: CGPoint(x: rightX - cornerLeadX, y: rect.maxY))

        // Bottom-right continuous corner.
        if cornerLeadX > 0 && cornerLeadY > 0 {
            path.addCurve(
                to: CGPoint(x: rightX, y: rect.maxY - cornerLeadY),
                control1: CGPoint(x: rightX - cornerLeadX * (1 - cornerTension), y: rect.maxY),
                control2: CGPoint(x: rightX, y: rect.maxY - cornerLeadY * (1 - cornerTension))
            )
        }

        // Right wall.
        path.addLine(to: CGPoint(x: rightX, y: rect.minY + flare))

        // Top-right concave fillet, flaring smoothly back into the bezel.
        if flare > 0 {
            path.addCurve(
                to: CGPoint(x: rect.maxX, y: rect.minY),
                control1: CGPoint(x: rightX, y: rect.minY + flare * (1 - filletTension)),
                control2: CGPoint(x: rect.maxX - flare * filletTension, y: rect.minY)
            )
        }

        path.closeSubpath()
        return path
    }
}

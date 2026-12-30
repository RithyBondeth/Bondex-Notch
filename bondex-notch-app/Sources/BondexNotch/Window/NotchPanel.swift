import AppKit
import QuickLookUI
import SwiftUI

/// The floating panel that hangs off the top edge of the display.
///
/// It is deliberately *not* activating: clicking a control in the notch must
/// never steal focus from whatever the user is typing in.
final class NotchPanel: NSPanel {

    init(contentRect: CGRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        // Above the menu bar, so the panel can overlap the notch itself.
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        // The panel is always black, whatever the system appearance. Without
        // this, on a Mac in Light mode every AppKit-drawn piece inside it used
        // light-mode colours: near-black placeholder text and a black caret in
        // the text fields, a dark-grey spinner, light context menus — all on
        // a black surface, and most of them close to invisible.
        appearance = NSAppearance(named: .darkAqua)

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false          // The SwiftUI layer draws its own shadow.
        isMovable = false
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true

        // Keep the panel out of screenshots of "windows" and out of Exposé.
        isExcludedFromWindowsMenu = true
        becomesKeyOnlyIfNeeded = true
    }

    /// Needed so Quick Capture, search, and settings text fields can receive
    /// keystrokes when the panel is used interactively.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override nonisolated func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        true
    }

    override nonisolated func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        guard let panel else { return }
        MainActor.assumeIsolated {
            ShelfQuickLook.shared.beginControl(panel)
        }
    }

    override nonisolated func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        guard let panel else { return }
        MainActor.assumeIsolated {
            ShelfQuickLook.shared.endControl(panel)
        }
    }
}

/// Hosting view that only accepts clicks inside the panel's currently visible
/// shape.
///
/// The window is fixed at its largest footprint so the SwiftUI spring can run
/// unimpeded, which means most of the window is transparent. Without this,
/// that transparent area would swallow clicks meant for the app underneath.
final class PassthroughHostingView<Content: View>: NSHostingView<Content> {

    /// Interactive region in this view's coordinate space. Supplied by the
    /// controller and re-read on every hit test, so it always matches state.
    var hitRegionProvider: () -> CGRect = { .zero }

    required init(rootView: Content) {
        super.init(rootView: rootView)
    }

    @available(*, unavailable)
    @MainActor required dynamic init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // `point` is in the (non-flipped) window frame's coordinates, where a
        // click on the top row of the screen arrives with y equal to the
        // window's height — inside by AppKit's rule, outside by `contains`.
        guard NotchGeometry.pointer(point, isIn: hitRegionProvider()) else { return nil }
        return super.hitTest(point)
    }
}

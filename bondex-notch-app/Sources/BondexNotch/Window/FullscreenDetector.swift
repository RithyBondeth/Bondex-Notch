import AppKit
import CoreGraphics

/// Detects whether a display is currently occupied by a full-screen Space or an
/// app-managed full-screen window (such as borderless games or video players).
///
/// The classification logic is pure and takes window snapshots directly so it
/// can be verified deterministically without spawning full-screen windows.
enum FullscreenDetector {

    /// macOS raises a display-spanning window at this level during active drag
    /// sessions; it is not an exclusive full-screen app.
    static let draggingWindowLayer = Int(CGWindowLevelForKey(.draggingWindow))

    struct WindowSnapshot: Equatable, Sendable {
        let windowID: CGWindowID
        let ownerPID: pid_t
        let layer: Int
        let alpha: Double
        let bounds: CGRect
    }

    struct DisplaySnapshot: Equatable, Sendable {
        let id: CGDirectDisplayID
        /// Display bounds in Core Graphics global coordinates (top-left origin).
        let cgBounds: CGRect
        /// Full AppKit screen frame.
        let screenFrame: CGRect
        /// AppKit visible frame (excluding menu bar & dock).
        let visibleFrame: CGRect
        let hasHardwareNotch: Bool
    }

    /// Returns whether `display` is currently covered by a full-screen session
    /// (either a native macOS full-screen Space or an app-managed full-screen
    /// window belonging to another process).
    static func isFullscreen(
        display: DisplaySnapshot,
        windows: [WindowSnapshot],
        frontmostPID: pid_t?,
        ownPID: pid_t,
        menuBarHiddenByApp: Bool
    ) -> Bool {
        // 1. Native full-screen Space or an app hiding the menu bar while a
        //    topmost window fills the display. On a notched Mac, normal Spaces
        //    always reserve `safeAreaInsets.top` in `visibleFrame`, whereas a
        //    native full-screen Space removes the menu bar (`visibleFrame.maxY == screenFrame.maxY`)
        //    and macOS sets `.hideMenuBar` / `.autoHideMenuBar` on the active app.
        let frontmostOnDisplay = windows.first {
            $0.layer == 0
                && $0.alpha > 0.01
                && $0.ownerPID != ownPID
                && !$0.bounds.intersection(display.cgBounds).isEmpty
        }?.ownerPID

        for window in windows {
            guard window.alpha > 0.01,
                  window.ownerPID != ownPID,
                  covers(window.bounds, display.cgBounds) else { continue }

            // Above-normal full-display windows (borderless games, keynote,
            // video overlays) — ignore macOS's drag-session overlay layer and
            // system wallpaper/desktop layers (layer < 0).
            if window.layer > 0, window.layer != draggingWindowLayer {
                if window.ownerPID == frontmostOnDisplay || window.ownerPID == frontmostPID {
                    return true
                }
            } else if window.layer == 0 {
                // Normal-level window filling the entire display while the
                // frontmost app is hiding the menu bar (native fullscreen Space
                // or VLC/browser fullscreen).
                let ownsFullscreen = window.ownerPID == frontmostPID
                    && (menuBarHiddenByApp || display.menuBarCollapsed)
                if ownsFullscreen, window.ownerPID == frontmostOnDisplay || frontmostOnDisplay == nil {
                    return true
                }
            }
        }

        return false
    }

    /// Allows 1pt of rounding tolerance on each edge for scaled displays.
    static func covers(_ window: CGRect, _ display: CGRect) -> Bool {
        guard !display.isEmpty else { return false }
        return window.insetBy(dx: -1, dy: -1).contains(display)
    }

    /// Live query for `screen` against the current Window Server state.
    @MainActor
    static func isScreenInFullscreen(_ screen: NSScreen) -> Bool {
        guard let displayID = screen.displayID,
              let windows = currentOnScreenWindows() else { return false }

        let snapshot = DisplaySnapshot(
            id: displayID,
            cgBounds: CGDisplayBounds(displayID),
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            hasHardwareNotch: screen.safeAreaInsets.top > 0
        )

        let options = NSApp.currentSystemPresentationOptions
        let menuBarHiddenByApp = !options.intersection([.hideMenuBar, .autoHideMenuBar]).isEmpty
        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let ownPID = ProcessInfo.processInfo.processIdentifier

        return isFullscreen(
            display: snapshot,
            windows: windows,
            frontmostPID: frontmostPID,
            ownPID: ownPID,
            menuBarHiddenByApp: menuBarHiddenByApp
        )
    }

    private static func currentOnScreenWindows() -> [WindowSnapshot]? {
        guard let entries = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return nil
        }

        return entries.compactMap { entry in
            guard let pid = (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let number = (entry[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue,
                  let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary)
            else { return nil }
            let alpha = (entry[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1
            return WindowSnapshot(
                windowID: number,
                ownerPID: pid,
                layer: layer,
                alpha: alpha,
                bounds: bounds
            )
        }
    }
}

private extension FullscreenDetector.DisplaySnapshot {
    /// True when the top strip normally occupied by the menu bar is gone.
    /// On a hardware-notch display a normal desktop always reserves the notch
    /// height, so zero top inset reliably signals a full-screen Space.
    var menuBarCollapsed: Bool {
        hasHardwareNotch && abs(screenFrame.maxY - visibleFrame.maxY) < 1
    }
}

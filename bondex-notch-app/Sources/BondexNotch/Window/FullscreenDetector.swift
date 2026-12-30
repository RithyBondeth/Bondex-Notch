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
    /// macOS Dock spawns its Mission Control / Exposé overview surfaces on this
    /// layer, distinct from Dock's persistent layer-20 backing window on normal
    /// desktops.
    static let missionControlWindowLayer = 18

    struct WindowSnapshot: Equatable, Sendable {
        let windowID: CGWindowID
        let ownerPID: pid_t
        let ownerName: String
        let layer: Int
        let alpha: Double
        let bounds: CGRect

        init(
            windowID: CGWindowID,
            ownerPID: pid_t,
            ownerName: String = "",
            layer: Int,
            alpha: Double,
            bounds: CGRect
        ) {
            self.windowID = windowID
            self.ownerPID = ownerPID
            self.ownerName = ownerName
            self.layer = layer
            self.alpha = alpha
            self.bounds = bounds
        }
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
            // video overlays) — ignore macOS's drag-session overlay layer,
            // Dock's persistent layer-20 desktop-backing window, and wallpaper
            // layers (layer < 0).
            if window.layer > 0,
               window.layer != draggingWindowLayer,
               window.ownerName != "Dock" {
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

    /// Returns whether macOS Mission Control / Exposé is actively presenting
    /// its overview on `display`.
    ///
    /// On a normal desktop, Dock holds a single full-screen backing window on
    /// layer 20 and no windows on layer 18. Entering Mission Control or Exposé
    /// surfaces Dock overview / Spaces-bar windows on layer 18 spanning the
    /// display.
    static func isMissionControlActive(
        display: DisplaySnapshot,
        windows: [WindowSnapshot]
    ) -> Bool {
        guard !display.cgBounds.isEmpty else { return false }
        let minimumSpan = display.cgBounds.width * 0.55
        return windows.contains { window in
            guard window.alpha > 0.01,
                  window.ownerName == "Dock",
                  window.layer == missionControlWindowLayer else { return false }
            let overlap = window.bounds.intersection(display.cgBounds)
            return !overlap.isEmpty && overlap.width >= minimumSpan
        }
    }

    /// Combined Window Server query for both full-screen and Mission Control
    /// state using a single `CGWindowListCopyWindowInfo` snapshot.
    @MainActor
    static func overlayState(for screen: NSScreen) -> (isFullscreen: Bool, isMissionControl: Bool) {
        guard let displayID = screen.displayID,
              let windows = currentOnScreenWindows() else { return (false, false) }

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

        let fullscreen = isFullscreen(
            display: snapshot,
            windows: windows,
            frontmostPID: frontmostPID,
            ownPID: ownPID,
            menuBarHiddenByApp: menuBarHiddenByApp
        )
        let missionControl = isMissionControlActive(display: snapshot, windows: windows)
        return (fullscreen, missionControl)
    }

    /// Live query for `screen` against the current Window Server state.
    @MainActor
    static func isScreenInFullscreen(_ screen: NSScreen) -> Bool {
        overlayState(for: screen).isFullscreen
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
            let ownerName = entry[kCGWindowOwnerName as String] as? String ?? ""
            return WindowSnapshot(
                windowID: number,
                ownerPID: pid,
                ownerName: ownerName,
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

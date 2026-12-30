import AppKit
import Combine
import QuartzCore
import QuickLookUI
import SwiftUI

/// Creates the panel, keeps it glued to the top of the active screen, and
/// routes pointer events into the view model.
@MainActor
final class NotchWindowController {

    private var panel: NotchPanel?
    private var hostingView: PassthroughHostingView<NotchRootView>?
    private var tracker: MouseTracker?
    private var keyMonitor: Any?
    private var scrollMonitor: Any?
    private var outsideClickMonitor: Any?
    private var localOutsideClickMonitor: Any?
    private var fullscreenTimer: Timer?
    private var gestureInterpreter = NotchGestureInterpreter()
    private var isTrackingMenu = false
    /// A pending move to the display the pointer went to, and which display.
    private var followWorkItem: DispatchWorkItem?
    private var followTargetID: CGDirectDisplayID?
    private var isMovingBetweenDisplays = false
    private var isConcealedByOverlay = false

    /// How long the pointer has to stay on another display before the notch
    /// follows it. Long enough that sweeping across a display on the way to a
    /// third, or nudging over the edge, does not drag the notch along.
    static let followDelay: TimeInterval = 0.45
    private var cancellables = Set<AnyCancellable>()

    private let environment: AppEnvironment

    init(environment: AppEnvironment) {
        self.environment = environment
        environment.requestKeyboardFocus = { [weak self] in
            self?.focusPanel()
            // The palette/composer is inserted by the same published state
            // change that requested focus. Repeat on the next run-loop turn so
            // its TextField exists before SwiftUI resolves @FocusState.
            DispatchQueue.main.async { self?.focusPanel() }
        }
    }

    func show(on screen: NSScreen) {
        environment.notch.updateGeometry(for: screen)

        let frame = environment.notch.geometry.windowFrame
        let panel = NotchPanel(contentRect: frame)

        let root = NotchRootView(environment: environment)
        let hosting = PassthroughHostingView(rootView: root)
        hosting.frame = CGRect(origin: .zero, size: frame.size)
        hosting.hitRegionProvider = { [weak self] in
            self?.environment.notch.hitRect ?? .zero
        }

        panel.contentView = hosting
        panel.setFrame(frame, display: true)

        self.panel = panel
        self.hostingView = hosting

        startTracking()
        startKeyboardMonitoring()
        startGestureMonitoring()
        startOutsideClickMonitoring()
        observeKeyFocus()
        observeOverlayInteractions()
        observeFullscreen()
        observeScreenChanges()
        // Through the same path as a display change, so a launch with only an
        // external display honours "Show synthetic notch on external displays"
        // instead of showing the panel regardless until the first change.
        repositionForCurrentScreen()
        refreshFullscreenState()
    }

    func hide() {
        tracker?.stop()
        tracker = nil
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
        if let localOutsideClickMonitor { NSEvent.removeMonitor(localOutsideClickMonitor) }
        localOutsideClickMonitor = nil
        fullscreenTimer?.invalidate()
        fullscreenTimer = nil
        panel?.orderOut(nil)
        panel = nil
        hostingView = nil
        cancellables.removeAll()
    }

    // MARK: Pointer

    private func focusPanel() {
        guard let panel else { return }
        // A nonactivating panel normally avoids stealing keyboard input. A
        // global shortcut is an explicit request to type here, so temporarily
        // allow it to become key without activating Bondex as a whole.
        panel.becomesKeyOnlyIfNeeded = false
        panel.makeKeyAndOrderFront(nil)
        // Do not install the hosting view as first responder here. The
        // Command Palette and Quick Capture use SwiftUI FocusState to select
        // their actual TextField on the next run-loop turn; making the hosting
        // view first responder afterwards steals that focus, especially when
        // the Settings window was previously key.
        DispatchQueue.main.async { [weak panel] in
            panel?.becomesKeyOnlyIfNeeded = true
        }
    }

    /// Gives keyboard focus back to whatever had it before the panel took it.
    ///
    /// A nonactivating panel that became key stays key after it collapses, so
    /// the next keystrokes — meant for the editor the user was in before Quick
    /// Capture or the palette — went to an invisible panel until they clicked
    /// back. (`resignKey()` does not do this; it only announces a change that
    /// has already happened.) Ordering the panel out lets the window server
    /// hand focus back to the active app; ordering it straight back in keeps
    /// the notch where it was, and on a collapsed notch there is nothing on
    /// screen to flicker.
    private func relinquishKeyFocus() {
        guard let panel, panel.isKeyWindow else { return }
        panel.orderOut(nil)
        panel.orderFrontRegardless()
    }

    /// Typing holds the panel open; losing focus — a click in another app —
    /// releases it. Collapsing returns focus to the app the user came from.
    private func observeKeyFocus() {
        guard let panel else { return }
        NotificationCenter.default
            .publisher(for: NSWindow.didBecomeKeyNotification, object: panel)
            .sink { [weak self] _ in
                self?.environment.notch.setHoldsOpenForKeyboard(true)
                self?.syncPanelMousePassthrough()
            }
            .store(in: &cancellables)
        NotificationCenter.default
            .publisher(for: NSWindow.didResignKeyNotification, object: panel)
            .sink { [weak self] _ in
                self?.environment.notch.setHoldsOpenForKeyboard(false)
                self?.syncPanelMousePassthrough()
            }
            .store(in: &cancellables)

        environment.notch.$state
            .removeDuplicates()
            .sink { [weak self] state in
                guard let self else { return }
                self.gestureInterpreter.reset()
                self.syncPanelMousePassthrough()
                guard !state.isExpanded else { return }
                // After the state change has been applied and the collapse
                // animation committed.
                DispatchQueue.main.async {
                    self.relinquishKeyFocus()
                    self.syncPanelMousePassthrough()
                }
            }
            .store(in: &cancellables)

        environment.notch.$measuredExpandedHeight
            .removeDuplicates()
            .sink { [weak self] _ in
                self?.syncPanelMousePassthrough()
            }
            .store(in: &cancellables)
    }

    /// A click anywhere outside the notch overlay closes the open panel —
    /// whether it lands in another app, on the desktop, in Bondex's Settings
    /// window, or in the transparent margin around the notch shape.
    private func startOutsideClickMonitoring() {
        if outsideClickMonitor == nil {
            outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] _ in
                onMainActor {
                    guard let self, !self.hasActiveModalOrOverlay else { return }
                    let liveRect = self.environment.notch.geometry.screenRect(
                        ofSize: self.environment.notch.contentSize
                    )
                    guard !NotchGeometry.pointer(NSEvent.mouseLocation, isIn: liveRect) else { return }
                    self.environment.notch.clickedOutside()
                }
            }
        }

        if localOutsideClickMonitor == nil {
            localOutsideClickMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] event in
                guard let self else { return event }
                let targetWindow = event.window
                let isPanelWindow = targetWindow === self.panel
                let isPanelChildWindow = targetWindow != nil
                    && (targetWindow?.parent === self.panel || targetWindow?.sheetParent === self.panel)
                let isStatusBarWindow = targetWindow.map {
                    String(describing: type(of: $0)).contains("StatusBar")
                } ?? false

                if Self.shouldDismissForLocalClick(
                    isExpanded: self.environment.notch.state.isExpanded,
                    hasActiveModalOrOverlay: self.hasActiveModalOrOverlay,
                    isPanelWindow: isPanelWindow,
                    isPanelChildWindow: isPanelChildWindow,
                    isStatusBarWindow: isStatusBarWindow,
                    locationInWindow: event.locationInWindow,
                    panelHitRect: self.environment.notch.hitRect
                ) {
                    self.environment.notch.clickedOutside()
                }
                return event
            }
        }
    }

    /// Pure classification for whether a local mouse-down event landed outside
    /// the notch overlay area and should dismiss it.
    static func shouldDismissForLocalClick(
        isExpanded: Bool,
        hasActiveModalOrOverlay: Bool,
        isPanelWindow: Bool,
        isPanelChildWindow: Bool,
        isStatusBarWindow: Bool,
        locationInWindow: CGPoint,
        panelHitRect: CGRect
    ) -> Bool {
        guard isExpanded, !hasActiveModalOrOverlay else { return false }
        if isStatusBarWindow || isPanelChildWindow { return false }
        if isPanelWindow {
            return !NotchGeometry.pointer(locationInWindow, isIn: panelHitRect)
        }
        return true
    }

    /// True while a context menu, share sheet, attached sheet, modal window, or
    /// Quick Look preview is presented on top of or alongside the notch.
    private var hasActiveModalOrOverlay: Bool {
        if isTrackingMenu || NSApp.modalWindow != nil || panel?.attachedSheet != nil {
            return true
        }
        if QLPreviewPanel.sharedPreviewPanelExists(), QLPreviewPanel.shared().isVisible {
            return true
        }
        return false
    }

    private func observeOverlayInteractions() {
        NotificationCenter.default
            .publisher(for: NSMenu.didBeginTrackingNotification)
            .sink { [weak self] _ in
                self?.isTrackingMenu = true
                self?.environment.notch.setHoldsOpenForOverlay(true)
                self?.syncPanelMousePassthrough()
            }
            .store(in: &cancellables)

        NotificationCenter.default
            .publisher(for: NSMenu.didEndTrackingNotification)
            .sink { [weak self] _ in
                self?.isTrackingMenu = false
                self?.environment.notch.setHoldsOpenForOverlay(false)
                self?.syncPanelMousePassthrough()
            }
            .store(in: &cancellables)
    }

    /// True while a text field in the panel is being edited — its field editor
    /// is first responder — so arrow keys belong to the caret.
    private var isEditingText: Bool {
        panel?.firstResponder is NSText
    }

    private func startKeyboardMonitoring() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) {
            [weak self] event in
            guard let self, self.panel?.isKeyWindow == true,
                  self.environment.notch.state.isExpanded else { return event }

            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

            // ⌘, opens Settings directly from the notch.
            if modifiers == .command, event.charactersIgnoringModifiers == "," {
                self.environment.notch.collapse()
                self.environment.requestSettingsPage?(.general)
                return nil
            }

            // ⌘K toggles the Command Palette while the panel is open.
            if modifiers == .command,
               event.charactersIgnoringModifiers?.lowercased() == "k" {
                if self.environment.commandPalette.isPresented {
                    self.environment.commandPalette.dismiss()
                } else {
                    self.environment.presentCommandPalette()
                }
                return nil
            }

            if self.environment.commandPalette.isPresented {
                switch event.keyCode {
                case 53: // Escape
                    self.environment.commandPalette.dismiss()
                    return nil
                case 125: // Down arrow
                    self.environment.commandPalette.moveSelection(
                        by: 1,
                        resultCount: self.environment.commandPaletteResults.count
                    )
                    return nil
                case 126: // Up arrow
                    self.environment.commandPalette.moveSelection(
                        by: -1,
                        resultCount: self.environment.commandPaletteResults.count
                    )
                    return nil
                case 36, 76: // Return or keypad Enter
                    self.environment.executeSelectedCommand()
                    return nil
                default:
                    return event
                }
            }

            // ⌘[ / ⌘] switch tabs even while a text field has focus.
            if modifiers == .command {
                if event.charactersIgnoringModifiers == "[" {
                    self.selectAdjacentTab(offset: -1)
                    return nil
                }
                if event.charactersIgnoringModifiers == "]" {
                    self.selectAdjacentTab(offset: 1)
                    return nil
                }
                // ⌘1–⌘9 on the Clipboard tab quick-copies the matching item.
                if self.environment.notch.tab == .clipboard,
                   let index = Self.digitIndex(for: event.keyCode) {
                    self.environment.notch.requestClipboardQuickCopy(index: index)
                    return nil
                }
            }

            switch event.keyCode {
            case 53: // Escape
                if self.environment.cameraMirror.isPresented {
                    self.environment.cameraMirror.dismiss()
                    return nil
                }
                if self.environment.notch.tab == .capture {
                    self.environment.quickCapture.cancelDraft()
                }
                // Collapsing also returns keyboard focus to the previous app.
                self.environment.notch.collapse()
                return nil
            case 123 where self.isEditingText, 124 where self.isEditingText:
                // Moving the caret in Quick Capture or a search field. Taking
                // these for tab switching made it impossible to edit a typo.
                return event
            case 123: // Left arrow
                self.selectAdjacentTab(offset: -1)
                return nil
            case 124: // Right arrow
                self.selectAdjacentTab(offset: 1)
                return nil
            default:
                return event
            }
        }
    }

    private static func digitIndex(for keyCode: UInt16) -> Int? {
        let topRow: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]
        let keypad: [UInt16] = [83, 84, 85, 86, 87, 88, 89, 91, 92]
        return topRow.firstIndex(of: keyCode) ?? keypad.firstIndex(of: keyCode)
    }

    // MARK: Trackpad & Scroll Gestures

    private func startGestureMonitoring() {
        guard scrollMonitor == nil else { return }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            return self.handleScrollGesture(event)
        }
    }

    struct ScrollGesturePolicy: Equatable {
        let allowVertical: Bool
        let allowHorizontal: Bool
        let horizontalTargetsMedia: Bool
    }

    /// Pure gate deciding whether a `.scrollWheel` event may drive panel
    /// gestures.
    ///
    /// - Events outside the live visible `hitRect` or with no hit view are
    ///   never intercepted, so the transparent window frame cannot hijack
    ///   scrolling from apps underneath.
    /// - Non-precise mouse wheels never trigger notch gestures.
    /// - Scrolling vertically while collapsed or peeking never opens the
    ///   overlay (users open the notch by hovering, clicking, hotkey, or
    ///   dragging a file — never accidentally while scrolling down a page).
    static func scrollGesturePolicy(
        locationInWindow: CGPoint,
        panelHitRect: CGRect,
        hasHitView: Bool,
        isPrecise: Bool,
        isExpanded: Bool,
        inHeaderZone: Bool,
        inScrollView: Bool,
        inTextOrControl: Bool,
        canSkipMediaTrack: Bool
    ) -> ScrollGesturePolicy {
        guard isPrecise,
              hasHitView,
              NotchGeometry.pointer(locationInWindow, isIn: panelHitRect),
              !inTextOrControl else {
            return ScrollGesturePolicy(
                allowVertical: false,
                allowHorizontal: false,
                horizontalTargetsMedia: false
            )
        }

        let allowVertical = isExpanded && (inHeaderZone || !inScrollView)
        let horizontalTargetsMedia = !isExpanded && canSkipMediaTrack
        let allowHorizontal = (isExpanded && (inHeaderZone || !inScrollView))
            || horizontalTargetsMedia

        return ScrollGesturePolicy(
            allowVertical: allowVertical,
            allowHorizontal: allowHorizontal,
            horizontalTargetsMedia: horizontalTargetsMedia
        )
    }

    private func handleScrollGesture(_ event: NSEvent) -> NSEvent? {
        guard environment.settings.preferences.gesturesEnabled,
              let panel,
              event.window === panel,
              !isConcealedByOverlay,
              !environment.commandPalette.isPresented else {
            return event
        }

        let isExpanded = environment.notch.state.isExpanded
        let hitRect = environment.notch.hitRect
        let hitView = NotchGeometry.pointer(event.locationInWindow, isIn: hitRect)
            ? hostingView?.hitTest(event.locationInWindow)
            : nil
        let context = NotchGestureInterpreter.hitContext(for: hitView)

        // Never hijack scrolling inside a text field, slider, or scroll view
        // unless the user is swiping in the top header band above the widgets.
        let topBandMinY = panel.contentView.map { $0.bounds.height - max(environment.notch.geometry.notchSize.height, 24) - 42 } ?? 0
        let inHeaderZone = event.locationInWindow.y >= topBandMinY
        let canSkipMediaTrack = environment.notch.state == .peek
            && environment.notch.peekContent == .media
            && environment.nowPlaying.nowPlaying?.supportsTransport == true

        let policy = Self.scrollGesturePolicy(
            locationInWindow: event.locationInWindow,
            panelHitRect: hitRect,
            hasHitView: hitView != nil,
            isPrecise: event.hasPreciseScrollingDeltas,
            isExpanded: isExpanded,
            inHeaderZone: inHeaderZone,
            inScrollView: context.inScrollView,
            inTextOrControl: context.inTextOrControl,
            canSkipMediaTrack: canSkipMediaTrack
        )

        guard policy.allowVertical || policy.allowHorizontal else { return event }

        let dx = NotchGestureInterpreter.normalizedDelta(
            event.scrollingDeltaX,
            isPrecise: event.hasPreciseScrollingDeltas,
            inverted: event.isDirectionInvertedFromDevice
        )
        let dy = NotchGestureInterpreter.normalizedDelta(
            event.scrollingDeltaY,
            isPrecise: event.hasPreciseScrollingDeltas,
            inverted: event.isDirectionInvertedFromDevice
        )

        let hasPhase = !event.phase.isEmpty
        let began = event.phase.contains(.began)
        let ended = !event.phase.intersection([.ended, .cancelled]).isEmpty
        let isMomentum = !event.momentumPhase.isEmpty

        if let action = gestureInterpreter.process(
            deltaX: dx,
            deltaY: dy,
            timestamp: event.timestamp,
            began: began,
            ended: ended,
            isMomentum: isMomentum,
            isPrecise: event.hasPreciseScrollingDeltas,
            hasPhase: hasPhase,
            allowVertical: policy.allowVertical,
            allowHorizontal: policy.allowHorizontal,
            horizontalTargetsMedia: policy.horizontalTargetsMedia,
            isExpanded: isExpanded
        ) {
            performGesture(action)
            return nil
        }

        return event
    }

    private func performGesture(_ action: NotchGestureInterpreter.Action) {
        Haptics.tap()
        switch action {
        case .expand:
            environment.notch.setPinned(true)
            environment.notch.expand()
        case .collapse:
            environment.notch.collapse()
        case .nextTab:
            selectAdjacentTab(offset: 1)
        case .previousTab:
            selectAdjacentTab(offset: -1)
        case .nextTrack:
            environment.nowPlaying.next()
        case .previousTrack:
            environment.nowPlaying.previous()
        }
    }

    private func selectAdjacentTab(offset: Int) {
        let tabs = environment.availableTabs
        guard let current = tabs.firstIndex(of: environment.notch.tab), !tabs.isEmpty else {
            return
        }
        let destination = (current + offset + tabs.count) % tabs.count
        Haptics.alignment()
        withAnimation(Motion.tabPill(environment.settings.motion)) {
            environment.notch.tab = tabs[destination]
        }
    }

    private func startTracking() {
        let tracker = MouseTracker { [weak self] location in
            self?.handlePointer(at: location)
        }
        tracker.start()
        self.tracker = tracker
    }

    private func handlePointer(at location: CGPoint) {
        if environment.settings.preferences.notchDisplay == .followPointer {
            follow(pointerAt: location)
        }
        syncPanelMousePassthrough(pointer: location)
        // Only react to the pointer on the screen the panel lives on. With
        // AppKit's mouse rule, not `contains`: the top row of the screen — where
        // a pointer thrown at the notch comes to rest — has y equal to the
        // frame's maxY, and `contains` dropped every one of those events here.
        guard let panel, panel.isVisible, let screen = panel.screen ?? NSScreen.main else {
            return
        }
        guard NotchGeometry.pointer(location, isIn: screen.frame)
                || environment.notch.state.isExpanded else {
            return
        }
        environment.notch.pointerMoved(to: location)
    }

    /// Pure classification for WindowServer-level mouse & scroll pass-through.
    ///
    /// Keeping `ignoresMouseEvents = true` whenever the pointer sits in the
    /// transparent margin outside the visible notch silhouette ensures apps
    /// underneath receive every click and scroll-wheel event directly.
    static func shouldIgnoreMouseEvents(
        isConcealedByOverlay: Bool,
        isDropTargeted: Bool,
        hasActiveModalOrOverlay: Bool,
        isKeyWindow: Bool,
        isPointerDragging: Bool,
        pointer: CGPoint,
        interactiveRect: CGRect
    ) -> Bool {
        if isConcealedByOverlay { return true }
        if isDropTargeted || hasActiveModalOrOverlay || isKeyWindow || isPointerDragging {
            return false
        }
        return !NotchGeometry.pointer(pointer, isIn: interactiveRect)
    }

    private func syncPanelMousePassthrough(pointer: CGPoint = NSEvent.mouseLocation) {
        guard let panel, !isMovingBetweenDisplays else { return }
        let isExpanded = environment.notch.state.isExpanded
        let interactiveRect: CGRect
        if isExpanded {
            interactiveRect = environment.notch.geometry
                .screenRect(ofSize: environment.notch.contentSize)
                .insetBy(dx: -4, dy: -4)
        } else {
            interactiveRect = environment.notch.geometry.hoverRect(
                ofSize: environment.notch.contentSize,
                isExpanded: false
            )
        }
        let shouldIgnore = Self.shouldIgnoreMouseEvents(
            isConcealedByOverlay: isConcealedByOverlay,
            isDropTargeted: environment.notch.isDropTargeted,
            hasActiveModalOrOverlay: hasActiveModalOrOverlay,
            isKeyWindow: panel.isKeyWindow,
            isPointerDragging: NSEvent.pressedMouseButtons != 0,
            pointer: pointer,
            interactiveRect: interactiveRect
        )
        if panel.ignoresMouseEvents != shouldIgnore {
            panel.ignoresMouseEvents = shouldIgnore
        }
    }

    // MARK: Fullscreen & Mission Control auto-hide

    private func observeFullscreen() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .sink { [weak self] _ in onMainActor { self?.refreshFullscreenState() } }
            .store(in: &cancellables)
        workspace.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .sink { [weak self] notification in
                onMainActor {
                    guard let self else { return }
                    self.refreshFullscreenState()
                    // Switching to another app (click in Dock, ⌘Tab, or clicking
                    // a window that consumes global mouse events) also dismisses
                    // an unlocked open notch overlay cleanly.
                    let activated = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                    if activated?.processIdentifier != ProcessInfo.processInfo.processIdentifier,
                       !self.hasActiveModalOrOverlay {
                        self.environment.notch.clickedOutside()
                    }
                }
            }
            .store(in: &cancellables)
        // Re-verify placement and overlay concealment after display wake or
        // Fast User Switching so the panel never stays stuck hidden or shifted.
        workspace.publisher(for: NSWorkspace.screensDidWakeNotification)
            .sink { [weak self] _ in
                onMainActor {
                    self?.repositionForCurrentScreen()
                    self?.refreshFullscreenState()
                }
            }
            .store(in: &cancellables)
        workspace.publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in
                onMainActor {
                    self?.repositionForCurrentScreen()
                    self?.refreshFullscreenState()
                }
            }
            .store(in: &cancellables)
        workspace.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification)
            .sink { [weak self] _ in
                onMainActor {
                    self?.repositionForCurrentScreen()
                    self?.refreshFullscreenState()
                }
            }
            .store(in: &cancellables)

        environment.settings.preferencesDidChange
            .map { [$0.hideInFullscreen, $0.hideInMissionControl] }
            .removeDuplicates()
            .sink { [weak self] _ in self?.refreshFullscreenState() }
            .store(in: &cancellables)

        // Explicit open (e.g., global shortcut) overrides fullscreen concealment
        // until the user collapses the panel again; file drags override both.
        Publishers.CombineLatest(
            environment.notch.$state.map(\.isExpanded).removeDuplicates(),
            environment.notch.$isDropTargeted.removeDuplicates()
        )
        .sink { [weak self] _, _ in
            DispatchQueue.main.async { self?.syncFullscreenPanelVisibility() }
        }
        .store(in: &cancellables)

        // Borderless fullscreen apps (HTML5 fullscreen video, games) and Mission
        // Control do not always post Space change notifications. A gentle,
        // high-tolerance check keeps them accurate while staying silent when the
        // display is asleep/locked or both auto-hide options are off.
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            onMainActor { self?.refreshFullscreenState() }
        }
        timer.tolerance = 0.35
        RunLoop.main.add(timer, forMode: .common)
        fullscreenTimer = timer
    }

    private func refreshFullscreenState() {
        guard environment.isDisplayActive else { return }
        let prefs = environment.settings.preferences
        guard prefs.hideInFullscreen || prefs.hideInMissionControl else {
            environment.notch.setFullscreen(false)
            environment.notch.setMissionControl(false)
            syncFullscreenPanelVisibility()
            return
        }
        guard let panel, let screen = panel.screen ?? NSScreen.main else { return }
        let overlay = FullscreenDetector.overlayState(for: screen)
        environment.notch.setFullscreen(overlay.isFullscreen)
        environment.notch.setMissionControl(overlay.isMissionControl)
        syncFullscreenPanelVisibility()
    }

    private func syncFullscreenPanelVisibility() {
        guard let panel, !isMovingBetweenDisplays else { return }
        let hideForFullscreen = environment.notch.isHiddenInFullscreen
            && !environment.notch.state.isExpanded
            && !environment.notch.isDropTargeted
        let hideForMissionControl = environment.notch.isHiddenInMissionControl
            && !environment.notch.isDropTargeted
        let shouldConceal = hideForFullscreen || hideForMissionControl
        guard shouldConceal != isConcealedByOverlay else {
            syncPanelMousePassthrough()
            return
        }
        isConcealedByOverlay = shouldConceal
        syncPanelMousePassthrough()

        let duration: TimeInterval = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.16
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            panel.animator().alphaValue = shouldConceal ? 0 : 1
        }
    }

    // MARK: Screen changes

    /// Resolution changes, display arrangement changes and clamshell mode all
    /// move the notch, so the frame is re-derived whenever AppKit says the
    /// screen set changed.
    private func observeScreenChanges() {
        NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.repositionForCurrentScreen()
                self?.refreshFullscreenState()
            }
            .store(in: &cancellables)

        // After the value is stored: `repositionForCurrentScreen` reads it back,
        // and reading it from `$preferences` (willSet) inverted the toggle.
        environment.settings.preferencesDidChange
            .map(\.notchDisplay)
            .removeDuplicates()
            .sink { [weak self] _ in self?.repositionForCurrentScreen() }
            .store(in: &cancellables)

        // Live geometry refresh when silhouette (attached vs floating island) or
        // camera-fit calibration sliders change in Settings › Appearance.
        environment.settings.preferencesDidChange
            .map { prefs in
                "\(prefs.notchSilhouette.rawValue)|\(prefs.cameraFitWidthOffset)|\(prefs.cameraFitHeightOffset)"
            }
            .removeDuplicates()
            .sink { [weak self] _ in
                guard let self, let screen = self.panel?.screen ?? NSScreen.main else { return }
                self.place(on: screen)
            }
            .store(in: &cancellables)
    }

    /// Puts the panel on the display its setting calls for, or hides it.
    private func repositionForCurrentScreen() {
        guard let panel else { return }
        cancelFollow()
        let screens = NSScreen.screens
        let target = NotchPlacement.target(
            for: environment.settings.preferences.notchDisplay,
            among: screens.compactMap(NotchPlacement.Display.init),
            pointer: NSEvent.mouseLocation,
            main: NSScreen.main.flatMap(NotchPlacement.Display.init)
        )
        guard let target, let screen = screens.first(where: { $0.displayID == target.id }) else {
            panel.orderOut(nil)
            return
        }
        place(on: screen)
        panel.orderFrontRegardless()
        refreshFullscreenState()
    }

    private func place(on screen: NSScreen) {
        guard let panel else { return }
        environment.notch.updateGeometry(for: screen)
        let frame = Self.pixelAligned(environment.notch.geometry.windowFrame, scale: screen.backingScaleFactor)
        panel.setFrame(frame, display: true)
        hostingView?.frame = CGRect(origin: .zero, size: frame.size)
        Log.window.debug("Placed notch panel at \(NSStringFromRect(frame), privacy: .public)")
    }

    /// Snaps the window frame to the display's backing pixel grid so notch
    /// fillets and hairline strokes stay razor-sharp across scaled monitors.
    static func pixelAligned(_ rect: CGRect, scale: CGFloat) -> CGRect {
        let factor = max(scale, 1)
        func snap(_ value: CGFloat) -> CGFloat { (value * factor).rounded() / factor }
        let minX = snap(rect.minX)
        let minY = snap(rect.minY)
        return CGRect(
            x: minX,
            y: minY,
            width: snap(rect.maxX) - minX,
            height: snap(rect.maxY) - minY
        )
    }

    // MARK: Following the pointer

    /// Moves the notch to the display the pointer is on, once it has settled
    /// there — or at once when it is heading straight for the notch.
    private func follow(pointerAt location: CGPoint) {
        guard let panel, panel.isVisible, !isMovingBetweenDisplays,
              let current = panel.screen?.displayID,
              let screen = NSScreen.screens.first(where: {
                  NotchGeometry.pointer(location, isIn: $0.frame)
              }),
              let target = screen.displayID,
              target != current else {
            cancelFollow()
            return
        }
        // Never pull the panel out from under someone using it.
        guard canLeaveCurrentDisplay else {
            cancelFollow()
            return
        }

        // Pushed into the top centre of the other display: the notch is
        // wanted there now, not in half a second.
        let prefs = environment.settings.preferences
        let geometry = NotchGeometry.measure(
            screen: screen,
            silhouette: prefs.notchSilhouette,
            widthOffset: CGFloat(prefs.cameraFitWidthOffset),
            heightOffset: CGFloat(prefs.cameraFitHeightOffset)
        )
        if NotchGeometry.pointer(location, isIn: geometry.hoverRect(for: .collapsed)) {
            cancelFollow()
            move(to: screen)
            return
        }

        guard followTargetID != target else { return }
        cancelFollow()
        followTargetID = target
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.followWorkItem = nil
            self.followTargetID = nil
            let pointer = NSEvent.mouseLocation
            guard self.canLeaveCurrentDisplay,
                  let screen = NSScreen.screens.first(where: { $0.displayID == target }),
                  NotchGeometry.pointer(pointer, isIn: screen.frame) else { return }
            self.move(to: screen)
        }
        followWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.followDelay, execute: work)
    }

    private var canLeaveCurrentDisplay: Bool {
        !environment.notch.state.isExpanded && !environment.notch.isDropTargeted
    }

    private func cancelFollow() {
        followWorkItem?.cancel()
        followWorkItem = nil
        followTargetID = nil
    }

    /// A quick fade out, offscreen frame swap, and fade back in on the new
    /// display, so the window server never stretches pixels between monitors.
    private func move(to screen: NSScreen) {
        guard let panel, let target = screen.displayID else { return }
        isMovingBetweenDisplays = true
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.08
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            onMainActor {
                guard let self, let panel = self.panel else { return }
                panel.orderOut(nil)
                CATransaction.flush()
                // Looked up again: the display may have gone during the fade.
                if let screen = NSScreen.screens.first(where: { $0.displayID == target }) {
                    self.place(on: screen)
                }
                self.isConcealedByOverlay = false
                panel.orderFrontRegardless()
                CATransaction.flush()
                let overlay = panel.screen.map { FullscreenDetector.overlayState(for: $0) }
                    ?? (isFullscreen: false, isMissionControl: false)
                self.environment.notch.setFullscreen(overlay.isFullscreen)
                self.environment.notch.setMissionControl(overlay.isMissionControl)
                let shouldHide = (self.environment.notch.isHiddenInFullscreen
                    && !self.environment.notch.state.isExpanded)
                    || self.environment.notch.isHiddenInMissionControl
                let targetAlpha: CGFloat = shouldHide ? 0 : 1
                self.isConcealedByOverlay = shouldHide
                NSAnimationContext.runAnimationGroup({ context in
                    context.duration = 0.16
                    panel.animator().alphaValue = targetAlpha
                }, completionHandler: { [weak self] in
                    onMainActor {
                        self?.isMovingBetweenDisplays = false
                        self?.syncPanelMousePassthrough()
                    }
                })
            }
        })
    }
}

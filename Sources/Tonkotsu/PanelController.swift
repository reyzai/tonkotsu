import AppKit
import SwiftUI

final class GlassPanel: NSPanel {
    var onKeyEvent: ((NSEvent) -> Bool)?

    override var canBecomeKey: Bool { true }

    override func keyDown(with event: NSEvent) {
        if let onKeyEvent, onKeyEvent(event) { return }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        if let onKeyEvent {
            if let esc = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53),
               onKeyEvent(esc) { return }
        }
        super.cancelOperation(sender)
    }
}

@MainActor
final class PanelController: NSObject, ObservableObject, NSWindowDelegate {
    let state: AppState
    private var panel: GlassPanel?
    private(set) var isVisible = false
    @Published private(set) var isPinned = false
    private var lastAgendaHeight: CGFloat?

    func currentPanelSize() -> NSSize {
        let mainHeight = PanelLayout.height(
            showAgenda: state.settings.showAgenda,
            agendaHeight: lastAgendaHeight ?? state.estimatedAgendaHeight()
        )
        guard state.detailEvent != nil else {
            return NSSize(width: PanelLayout.width, height: mainHeight)
        }
        let layout = PanelLayout.detailLayout(
            detailHeight: state.currentDetailHeight,
            rowMidY: state.detailRowMidY,
            mainHeight: mainHeight
        )
        return NSSize(width: PanelLayout.width + EventDetailView.totalWidth, height: layout.totalHeight)
    }

    func resize(toAgendaHeight height: CGFloat, animated: Bool = true) {
        lastAgendaHeight = height
        resize(animated: animated)
    }

    func togglePinned() {
        isPinned.toggle()
    }
    weak var statusButton: NSStatusBarButton?

    var onOpenSettings: ((SettingsSection) -> Void)?

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var isAnimating = false
    /// Incremented on every show/hide; stale animation completions
    /// (e.g. a hide finishing after a quick reopen) check it before acting.
    private var animationGeneration = 0

    // The event detail card lives inside the main panel as a leading
    // section (see PanelView), so both stay in one key window.

    init(state: AppState) {
        self.state = state
        super.init()
    }

    func openSettings(_ section: SettingsSection) {
        state.selectedSettingsSection = section
        hide(animated: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            self.onOpenSettings?(section)
        }
    }

    // MARK: - Create

    private func makePanelIfNeeded() {
        guard panel == nil else { return }
        let size = currentPanelSize()
        let p = GlassPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = false
        p.isOpaque = false
        p.backgroundColor = .clear
        // No window shadow: the SwiftUI cards cast their own soft shadows.
        // A window shadow on a transparent panel draws a hard dark outline
        // around the whole panel's bounding shape.
        p.hasShadow = false
        p.isFloatingPanel = true
        p.level = .popUpMenu
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.delegate = self

        let host = NSHostingView(rootView: PanelView(state: state, controller: self))
        // PanelController sizes the window; the content must not.
        host.sizingOptions = []
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        host.translatesAutoresizingMaskIntoConstraints = false
        p.contentView = host

        p.onKeyEvent = { [weak self] event in
            guard let self else { return false }
            return self.handleKeyDown(event)
        }
        panel = p
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        // ⌘, → settings, ⌘Q → quit
        if modifiers.contains(.command), event.keyCode == 43 { // ,
            openSettings(.general)
            return true
        }
        if modifiers.contains(.command), event.charactersIgnoringModifiers == "q" {
            NSApp.terminate(nil)
            return true
        }
        if modifiers.contains(.command) || modifiers.contains(.option) || modifiers.contains(.control) {
            return false
        }
        switch event.keyCode {
        case 53: // esc
            if state.detailEvent != nil {
                hideDetail(animated: true)
            } else {
                hide(animated: true)
            }
            return true
        case 123: // ←
            state.changeMonth(by: -1)
            return true
        case 124: // →
            state.changeMonth(by: 1)
            return true
        case 125: // ↓
            state.moveSelection(byDays: 7)
            return true
        case 126: // ↑
            state.moveSelection(byDays: -7)
            return true
        case 36, 76: // return / keypad enter → open selected day in Calendar
            state.openDateInCalendar(state.selectedDate)
            return true
        case 15: // r → today
            state.goToday()
            return true
        default:
            return false
        }
    }

    // MARK: - Layout

    private func screenFrame(of button: NSStatusBarButton) -> NSRect {
        // The status-bar button lives in its own small window, so converting
        // to nil yields window-local coordinates. Go via the window's
        // content view + convertToScreen to get true screen coordinates.
        if let window = button.window, let contentView = window.contentView {
            return window.convertToScreen(button.convert(button.bounds, to: contentView))
        }
        return button.convert(button.bounds, to: nil)
    }

    private var isMouseOverStatusButton: Bool {
        guard let statusButton else { return false }
        // The menu bar is a little taller than the button; count all of it.
        return screenFrame(of: statusButton).insetBy(dx: 0, dy: -10).contains(NSEvent.mouseLocation)
    }

    private func anchorFrame(for size: NSSize) -> NSRect {
        guard let button = statusButton, button.window != nil else {
            return unanchoredFrame(for: size)
        }
        let buttonFrame = screenFrame(of: button)
        if ProcessInfo.processInfo.environment["TONKOTSU_DEBUG"] == "1" {
            NSLog("Tonkotsu anchor: buttonScreenFrame=%@", NSStringFromRect(buttonFrame))
        }
        // macOS parks an item it has no room for at the screen's bottom edge;
        // open in the usual corner instead of anchoring to that.
        guard NSScreen.screens.contains(where: { $0.frame.contains(NSPoint(x: buttonFrame.midX, y: buttonFrame.minY)) }) else {
            return unanchoredFrame(for: size)
        }
        let screen = NSScreen.screens.first { NSIntersectsRect($0.visibleFrame, buttonFrame) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        // Anchor the main (right) portion under the menu-bar item; any
        // detail section extends to the left of it.
        var x = buttonFrame.midX + PanelLayout.width / 2 - size.width
        x = min(max(x, visible.minX + 8), max(visible.minX + 8, visible.maxX - size.width - 8))
        var y = buttonFrame.minY - size.height - 12
        // Keep a clear gap below the menu bar so the panel never opens
        // overlapping / clipped by it.
        let maxY = visible.maxY - 12
        if y + size.height > maxY { y = maxY - size.height }
        y = max(y, visible.minY + 8)
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// Top-right corner of the main screen, for when the menu-bar item isn't visible.
    private func unanchoredFrame(for size: NSSize) -> NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSRect(x: visible.maxX - size.width - 12, y: visible.maxY - size.height - 12, width: size.width, height: size.height)
    }

    func resize(animated: Bool = false) {
        guard let panel, isVisible else { return }
        let size = currentPanelSize()
        if panel.frame.size == size { return }
        let frame = anchorFrame(for: size)
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.32
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    // MARK: - Show / hide

    func toggle() {
        // Heal any desync between our flag and the actual window
        // (e.g. ordered out by a stale animation): only hide when the
        // panel really is on screen, otherwise (re)show it.
        if isVisible, panel?.isVisible == true {
            hide(animated: true)
        } else {
            show()
        }
    }

    func show() {
        makePanelIfNeeded()
        guard let panel else { return }
        if ProcessInfo.processInfo.environment["TONKOTSU_DEBUG"] == "1" {
            NSLog("Tonkotsu show called, currentFrame=%@", NSStringFromRect(panel.frame))
        }
        state.reloadEvents()
        animationGeneration += 1
        let generation = animationGeneration
        let size = currentPanelSize()
        let frame = anchorFrame(for: size)
        var startFrame = frame
        startFrame.origin.y += 4 // slide down into place (screen coords: y grows upwards)
        panel.setFrame(startFrame, display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        isVisible = true
        isAnimating = true
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrameOrigin(frame.origin)
        }, completionHandler: { [weak self, weak panel] in
            MainActor.assumeIsolated {
                guard let self, self.animationGeneration == generation, self.isVisible else { return }
                self.isAnimating = false
                panel?.alphaValue = 1
            }
        })
        // Safety net: if an interrupted animation left the alpha stuck,
        // restore it shortly after a normal show.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, self.animationGeneration == generation, self.isVisible, let panel = self.panel else { return }
            if panel.alphaValue < 0.99 {
                panel.orderFrontRegardless()
                panel.alphaValue = 1
            }
        }
        installMonitors()
    }

    func hide(animated: Bool = true) {
        if ProcessInfo.processInfo.environment["TONKOTSU_DEBUG"] == "1" {
            NSLog("Tonkotsu hide called isVisible=%@ pinned=%@", isVisible.description, isPinned.description)
        }
        guard isVisible, let panel else { return }
        animationGeneration += 1
        let generation = animationGeneration
        isVisible = false
        removeMonitors()
        hideDetail(animated: true)
        if animated {
            panel.resignKey()
            let target = panel.frame
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().alphaValue = 0
                var origin = target.origin
                origin.y += 5
                panel.animator().setFrameOrigin(origin)
            }, completionHandler: { [weak self, weak panel] in
                MainActor.assumeIsolated {
                    // A reopen that started before this fade-out finished
                    // owns the window now — don't order it out.
                    guard let self, self.animationGeneration == generation, !self.isVisible else { return }
                    panel?.orderOut(nil)
                }
            })
        } else {
            panel.alphaValue = 0
            panel.orderOut(nil)
        }
    }

    // MARK: - Event detail panel

    func showDetail(event: CalendarEventItem, rowMidFromPanelTop: CGFloat) {
        guard isVisible, panel != nil else { return }
        if state.detailEvent?.id == event.id {
            hideDetail(animated: true)
            return
        }
        state.detailRowMidY = rowMidFromPanelTop
        state.detailMeasuredHeight = 0
        state.detailEvent = event
        // Instant resize: no sliding/clipping animation as the window grows.
        resize(animated: false)
    }

    func hideDetail(animated: Bool = true) {
        guard state.detailEvent != nil else { return }
        state.detailEvent = nil
        resize(animated: false)
    }

    // (Detail card is rendered inside the main panel — see PanelView.)

    // (Detail positioning is pure layout inside PanelView.)

    // MARK: - Outside clicks

    private func installMonitors() {
        removeMonitors()
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.isPinned else { return }
                // The system delivers clicks on our own menu-bar item here too.
                // Its action toggles the panel on mouse-up; hiding now would
                // make that action open it again.
                if self.isMouseOverStatusButton { return }
                self.hide(animated: true)
            }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, let panel = self.panel else { return event }
            if event.window === panel { return event }
            if let button = self.statusButton, event.window === button.window { return event }
            Task { @MainActor [weak self] in
                guard let self, !self.isPinned else { return }
                // Don't fight the status-button toggle (handled on mouse-up).
                if event.window === self.statusButton?.window { return }
                self.hide(animated: true)
            }
            return event
        }
    }

    private func removeMonitors() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor); self.globalMonitor = nil }
        if let localMonitor { NSEvent.removeMonitor(localMonitor); self.localMonitor = nil }
    }

    func windowDidResignKey(_ notification: Notification) {
        if ProcessInfo.processInfo.environment["TONKOTSU_DEBUG"] == "1" {
            NSLog("Tonkotsu panel resigned key, isVisible=%@", isVisible.description)
        }
    }

    func windowWillClose(_ notification: Notification) {
        animationGeneration += 1
        isVisible = false
        removeMonitors()
        hideDetail(animated: false)
    }
}

// MARK: - Settings window

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var onShowPanel: (() -> Void)?
    private var onQuit: (() -> Void)?

    func show(state: AppState, section: SettingsSection, panelController: PanelController) {
        state.selectedSettingsSection = section
        if window == nil {
            let rect = NSRect(x: 0, y: 0, width: 680, height: 500)
            let w = NSWindow(contentRect: rect, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Tonkotsu Settings"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            // Transparent window background: the sidebar's glass shows the
            // desktop through it (translucent edge), the main area paints
            // its own solid background.
            w.backgroundColor = .clear
            w.isOpaque = false
            w.hasShadow = true
            w.minSize = NSSize(width: 620, height: 420)
            w.isReleasedWhenClosed = false
            w.delegate = self
            let host = NSHostingView(rootView: SettingsView(state: state, panelController: panelController))
            w.contentView = host
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(window?.contentView)
        if let window { state.selectedSettingsSection = section; _ = window }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
}

import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var state: AppState!
    private var statusItem: NSStatusItem!
    private var panelController: PanelController!
    private var settingsController = SettingsWindowController()
    private var cancellables = Set<AnyCancellable>()
    private var dayTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let state = AppState()
        self.state = state

        // Status item
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        if let button = item.button {
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        panelController = PanelController(state: state)
        panelController.statusButton = item.button
        panelController.onOpenSettings = { [weak self] section in
            guard let self, let state = self.state, let panel = self.panelController else { return }
            self.settingsController.show(state: state, section: section, panelController: panel)
        }

        state.settings.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.updateStatusItemTitle() }
            }
            .store(in: &cancellables)

        updateStatusItemTitle()
        state.reloadEvents()

        // Minute timer — refresh the menu-bar date and reload when the day flips.
        dayTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let state = self.state else { return }
                let before = state.selectedDate
                _ = before
                self.updateStatusItemTitle()
                // If the selected day was "today" and the date rolled over, follow today.
                if state.selectedDate.isToday == false,
                   Calendar.current.isDateInToday(state.selectedDate) {
                    state.selectedDate = Date().startOfDay
                }
                state.reloadEvents()
            }
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification, object: nil
        )

        // Debug/demo flags (also useful for screenshots and testing):
        //   --demo            sample events, no EventKit prompt
        //   --show-panel      open the popover shortly after launch
        //   --show-settings   open Settings shortly after launch
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--show-settings") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, let state = self.state, let panel = self.panelController else { return }
                self.settingsController.show(state: state, section: .general, panelController: panel)
            }
        }
        if args.contains("--register-login") {
            // One-time setup: register as a login item (SMAppService).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.state.settings.launchAtLogin = true
            }
        }
        if args.contains("--show-panel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                self?.panelController.show()
            }
        }

        state.calendarService.requestAccessIfNeeded()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    @objc private func systemDidWake() {
        state?.reloadEvents()
        updateStatusItemTitle()
    }

    @objc private func statusItemClicked() {
        guard let event = NSApp.currentEvent else { panelController.toggle(); return }
        if event.type == .rightMouseUp {
            showContextMenu()
        } else {
            panelController.toggle()
        }
    }

    private func showContextMenu() {
        guard let button = statusItem.button else { return }
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Open Calendar Panel", action: #selector(menuShowPanel), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Tonkotsu", action: #selector(menuQuit), keyEquivalent: "q"))
        menu.items.forEach { $0.target = self }
        // Present without activating the app (accessory app).
        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuShowPanel() { panelController.show() }
    @objc private func menuOpenSettings() {
        settingsController.show(state: state, section: .general, panelController: panelController)
    }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    private func updateStatusItemTitle() {
        guard let button = statusItem.button, let state else { return }
        let now = Date()
        let formatted = state.settings.menuBarFormat.string(for: now)
        let fullDate = DateFormatting.string("EEEE, MMMM d, yyyy", now)
        button.toolTip = fullDate
        button.font = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)

        if state.settings.menuBarPill {
            // Date inside a rounded outline pill (template image, tinted by the system).
            let pill = Self.pillImage(text: formatted, showIcon: state.settings.showMenuBarIcon)
            pill.accessibilityDescription = fullDate
            button.image = pill
            button.title = ""
            button.imagePosition = .imageOnly
        } else {
            button.title = formatted
            if state.settings.showMenuBarIcon {
                button.image = NSImage(systemSymbolName: "calendar", accessibilityDescription: "Tonkotsu")
                button.imagePosition = .imageLeading
            } else {
                button.image = nil
                button.imagePosition = .noImage
            }
        }
    }

    /// Renders "Dec 13" centered inside a rounded-rectangle outline as a
    /// 2x template image, so the menu bar tints stroke + text automatically.
    static func pillImage(text: String, showIcon: Bool) -> NSImage {
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let textSize = (text as NSString).size(withAttributes: attrs)
        let iconSide: CGFloat = 12
        let iconGap: CGFloat = 4
        let iconExtra = showIcon ? iconSide + iconGap : 0
        let height: CGFloat = 19
        let width = ceil(textSize.width + iconExtra + 14)
        let scale: CGFloat = 2

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(width * scale),
            pixelsHigh: Int(height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 32
        ) else { return NSImage() }
        rep.size = NSSize(width: width, height: height)

        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return NSImage() }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context

        let bounds = NSRect(x: 0.7, y: 0.7, width: width - 1.4, height: height - 1.4)
        let outline = NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6)
        NSColor.black.setStroke()
        outline.lineWidth = 1.0
        outline.stroke()

        var x: CGFloat = 7
        if showIcon,
           let symbol = NSImage(systemSymbolName: "calendar", accessibilityDescription: nil)?
               .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)) {
            symbol.draw(in: NSRect(x: x, y: (height - iconSide) / 2, width: iconSide, height: iconSide))
            x += iconExtra
        }
        (text as NSString).draw(
            at: NSPoint(x: x, y: (height - textSize.height) / 2),
            withAttributes: attrs
        )

        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: NSSize(width: width, height: height))
        image.addRepresentation(rep)
        image.isTemplate = true
        return image
    }
}

@main
@MainActor
struct TonkotsuMain {
    private static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.run()
    }
}

import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var state: AppState
    @ObservedObject var settings: AppSettings
    @ObservedObject var calendarService: CalendarService
    weak var panelController: PanelController?

    init(state: AppState, panelController: PanelController?) {
        self.state = state
        self.panelController = panelController
        _settings = ObservedObject(wrappedValue: state.settings)
        _calendarService = ObservedObject(wrappedValue: state.calendarService)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    // Solid window color + subtle gradient behind the glass
                    // cards so their refraction/rim is actually visible.
                    ZStack {
                        Color(nsColor: .windowBackgroundColor)
                        LinearGradient(
                            colors: [Color.blue.opacity(0.13), Color.purple.opacity(0.10), Color.pink.opacity(0.06)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                }
                .ignoresSafeArea(edges: .top)
        }
        .frame(minWidth: 620, minHeight: 420)
        .onAppear { calendarService.refreshAuthorization() }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color.clear.frame(height: 42) // traffic-light zone (no title bar)
            ForEach(SettingsSection.allCases) { section in
                Button {
                    state.selectedSettingsSection = section
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: section.symbol)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [section.tint.opacity(0.95), section.tint.opacity(0.65)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            }
                        Text(section.title)
                            .font(.system(size: 13, weight: state.selectedSettingsSection == section ? .semibold : .regular))
                            .foregroundStyle(state.selectedSettingsSection == section ? Color.white : Color.primary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background {
                        if state.selectedSettingsSection == section {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .glassEffect(.regular.tint(Color.accentColor.opacity(0.85)).interactive(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)
        .padding(.bottom, 12)
        .frame(width: 208)
        .background {
            // Translucent sidebar material extending all the way to the top
            // (under the traffic lights) — no title bar strip or step.
            Rectangle()
                .fill(.regularMaterial)
                .ignoresSafeArea(edges: .top)
        }
    }

    // MARK: Content routing

    @ViewBuilder
    private var content: some View {
        switch state.selectedSettingsSection {
        case .general: generalSection
        case .menuBar: menuBarSection
        case .calendarLayout: calendarSection
        case .calendars: calendarsSection
        case .about: aboutSection
        }
    }

    private func scroll<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 16) {
                content()
            }
            .padding(EdgeInsets(top: 34, leading: 22, bottom: 22, trailing: 22))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Sections

    private var generalSection: some View {
        scroll {
            SettingsCard(title: "Startup", symbol: "power.circle", tint: .gray) {
                ToggleRow(icon: "power", tint: .blue,
                          title: "Launch at login",
                          subtitle: "Open Tonkotsu automatically when you log in",
                          isOn: $settings.launchAtLogin)
            }

            SettingsCard(title: "Calendar access", symbol: "lock.fill", tint: .green) {
                HStack(spacing: 10) {
                    Image(systemName: authorizationSymbol)
                        .foregroundStyle(authorizationTint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(authorizationTitle)
                            .font(.system(size: 13, weight: .semibold))
                        Text(authorizationDetail)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    if calendarService.isDemoMode || !calendarService.isAuthorized {
                        Button("Grant access") {
                            Task { await calendarService.requestAccess(); state.reloadEvents() }
                        }
                        .buttonStyle(.glassProminent)
                    }
                }
                if !calendarService.isAuthorized && !calendarService.isDemoMode {
                    Button {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Label("Open System Settings", systemImage: "gearshape")
                    }
                    .buttonStyle(.glass)
                }
            }

            SettingsCard(title: "Actions", symbol: "bolt.fill", tint: .purple) {
                HStack(spacing: 10) {
                    Button {
                        panelController?.show()
                    } label: {
                        Label("Show calendar panel", systemImage: "calendar")
                    }
                    .buttonStyle(.glass)
                    Button(role: .destructive) {
                        NSApp.terminate(nil)
                    } label: {
                        Label("Quit Tonkotsu", systemImage: "power")
                    }
                    .buttonStyle(.glass)
                    Spacer()
                }
            }
        }
    }

    private var menuBarSection: some View {
        scroll {
            SettingsCard(title: "Preview", symbol: "menubar.rectangle", tint: .blue) {
                HStack(spacing: 12) {
                    HStack(spacing: 6) {
                        if settings.showMenuBarIcon {
                            Image(systemName: "calendar")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        Text(settings.menuBarFormat.sample)
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    }
                    .padding(.horizontal, settings.menuBarPill ? 10 : 0)
                    .padding(.vertical, settings.menuBarPill ? 4 : 0)
                    .overlay {
                        if settings.menuBarPill {
                            Capsule().strokeBorder(Color.primary.opacity(0.75), lineWidth: 1.3)
                        }
                    }
                    Text(DateFormatting.string("EEEE, MMMM d, yyyy", Date()))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassEffect(.clear.tint(Color.accentColor.opacity(0.12)), in: Capsule())
            }

            SettingsCard(title: "Date format", symbol: "calendar.day.timeline.leading", tint: .blue) {
                VStack(spacing: 6) {
                    ForEach(MenuBarFormat.allCases) { format in
                        Button {
                            settings.menuBarFormat = format
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: settings.menuBarFormat == format ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(settings.menuBarFormat == format ? Color.accentColor : .secondary)
                                Text(format.label)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(format.sample)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background {
                                if settings.menuBarFormat == format {
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .glassEffect(.regular.tint(Color.accentColor.opacity(0.28)).interactive(), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                } else {
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .fill(Color.primary.opacity(0.045))
                                }
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            SettingsCard(title: "Appearance", symbol: "eye", tint: .indigo) {
                VStack(spacing: 14) {
                    ToggleRow(icon: "capsule.fill", tint: .blue,
                              title: "Pill background",
                              subtitle: "Show the date inside a rounded outline pill in the menu bar",
                              isOn: $settings.menuBarPill)
                    Divider()
                    ToggleRow(icon: "calendar.badge", tint: .blue,
                              title: "Show calendar icon",
                              subtitle: "Show a small calendar icon next to the date in the menu bar",
                              isOn: $settings.showMenuBarIcon)
                }
            }
        }
    }

    private var calendarSection: some View {
        scroll {
            SettingsCard(title: "Layout", symbol: "calendar", tint: .orange) {
                VStack(spacing: 14) {
                    ToggleRow(icon: "calendar.weekday", tint: .orange,
                              title: "Start week on Monday",
                              subtitle: "Monday first, Sunday last",
                              isOn: Binding(get: { settings.startWeekOnMonday }, set: { settings.startWeekOnMonday = $0 }))
                    Divider()
                    ToggleRow(icon: "number", tint: .purple,
                              title: "Show week numbers",
                              subtitle: "ISO week number on the left of each row",
                              isOn: $settings.showWeekNumbers)
                    Divider()
                    ToggleRow(icon: "sun.max.fill", tint: .yellow,
                              title: "Highlight weekends",
                              subtitle: "Shade Saturday and Sunday cells",
                              isOn: $settings.highlightWeekends)
                }
            }

            SettingsCard(title: "Events", symbol: "circle.hexagongrid.fill", tint: .green) {
                VStack(spacing: 14) {
                    ToggleRow(icon: "circle.fill", tint: .green,
                              title: "Show event dots",
                              subtitle: "Colored dot for each busy calendar under a day",
                              isOn: $settings.showEventDots)
                    Divider()
                    ToggleRow(icon: "list.bullet.clipboard.fill", tint: .blue,
                              title: "Show agenda",
                              subtitle: "Events for the selected day under the calendar",
                              isOn: $settings.showAgenda)
                }
            }
        }
    }

    private var calendarsSection: some View {
        scroll {
            if calendarService.isDemoMode {
                SettingsCard(title: "Demo mode", symbol: "sparkles", tint: .orange) {
                    HStack(spacing: 10) {
                        Text("You're seeing sample events. Grant Calendar access to show your real calendars.")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Grant access") {
                            Task { await calendarService.requestAccess(); state.reloadEvents() }
                        }
                        .buttonStyle(.glassProminent)
                    }
                }
            }

            SettingsCard(title: "Calendars", symbol: "list.bullet.rectangle.fill", tint: .green) {
                if calendarService.calendarListItems.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("No calendars available")
                            .font(.system(size: 13, weight: .semibold))
                        Text(calendarService.isAuthorized ? "Your calendars list is empty." : "Grant Calendar access to list your calendars here. Hidden calendars are excluded from dots and the agenda.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Refresh") { calendarService.refreshCalendars(); state.reloadEvents() }
                            .buttonStyle(.glass)
                    }
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(calendarService.calendarListItems.enumerated()), id: \.element.id) { index, item in
                            HStack(spacing: 10) {
                                Circle().fill(item.color.color).frame(width: 12, height: 12)
                                    .shadow(color: item.color.color.opacity(0.4), radius: 3)
                                Text(item.title)
                                    .font(.system(size: 13, weight: .medium))
                                Spacer()
                                Toggle(item.title, isOn: Binding(
                                    get: { item.isVisible },
                                    set: { visible in
                                        calendarService.setCalendarVisible(item.id, visible: visible)
                                        state.reloadEvents()
                                    }
                                ))
                                .labelsHidden()
                                .toggleStyle(.switch)
                            }
                            .padding(.vertical, 8)
                            if index < calendarService.calendarListItems.count - 1 { Divider() }
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    calendarService.refreshCalendars()
                    state.reloadEvents()
                } label: { Label("Refresh calendars", systemImage: "arrow.clockwise") }
                .buttonStyle(.glass)
                Button {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                        NSWorkspace.shared.open(url)
                    }
                } label: { Label("Privacy settings…", systemImage: "lock.shield") }
                .buttonStyle(.glass)
                Spacer()
            }
        }
    }

    private var aboutSection: some View {
        scroll {
            VStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 96, height: 96)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: .black.opacity(0.2), radius: 16, y: 8)

                Text("Tonkotsu")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
                Text("Your month, served in the menu bar. A small native calendar for macOS with a month grid, an agenda and keyboard shortcuts.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
                    .fixedSize(horizontal: false, vertical: true)

                Link(destination: URL(string: "https://reyz.ai")!) {
                    Text("Brought to you by \(Text("Reyz.ai").fontWeight(.semibold))")
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
    }

    // MARK: Authorization copy

    private var authorizationSymbol: String {
        switch calendarService.authorizationStatus {
        case .fullAccess, .writeOnly: return "checkmark.circle.fill"
        case .denied: return "xmark.circle.fill"
        case .restricted: return "lock.circle.fill"
        case .notDetermined: return "questionmark.circle.fill"
        @unknown default: return "exclamationmark.circle.fill"
        }
    }

    private var authorizationTint: Color {
        switch calendarService.authorizationStatus {
        case .fullAccess, .writeOnly: return .green
        case .denied, .restricted: return .red
        default: return .orange
        }
    }

    private var authorizationTitle: String {
        if calendarService.isDemoMode { return "Demo events" }
        switch calendarService.authorizationStatus {
        case .fullAccess, .writeOnly: return "Calendar access granted"
        case .denied: return "Calendar access denied"
        case .restricted: return "Calendar access restricted"
        case .notDetermined: return "Calendar access not requested"
        @unknown default: return "Calendar access unknown"
        }
    }

    private var authorizationDetail: String {
        if calendarService.isDemoMode { return "Sample events are shown until you grant access." }
        switch calendarService.authorizationStatus {
        case .fullAccess, .writeOnly: return "\(calendarService.calendars.count) calendar\(calendarService.calendars.count == 1 ? "" : "s") loaded from Calendar.app."
        case .denied: return "Enable Tonkotsu under Privacy & Security → Calendars in System Settings."
        case .restricted: return "Calendar access is restricted on this Mac (parental controls / MDM)."
        case .notDetermined: return "Grant access to show your real events, dots and agenda."
        @unknown default: return "Open Privacy settings to check."
        }
    }
}

// MARK: - Components

private struct SettingsCard<Content: View>: View {
    var title: String
    var symbol: String
    var tint: Color
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.08), radius: 12, x: 0, y: 5)
    }
}

private struct ToggleRow: View {
    var icon: String
    var tint: Color
    var title: String
    var subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}

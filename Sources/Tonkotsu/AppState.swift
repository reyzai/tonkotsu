import Foundation
import SwiftUI
import Combine
import ServiceManagement

// MARK: - Settings

enum MenuBarFormat: String, CaseIterable, Identifiable {
    case weekdayDay
    case weekdayShortDate
    case monthDay
    case dayOnly
    case fullDate

    var id: String { rawValue }

    var label: String {
        switch self {
        case .weekdayDay: return "Weekday + day"
        case .weekdayShortDate: return "Weekday, month + day"
        case .monthDay: return "Month + day"
        case .dayOnly: return "Day only"
        case .fullDate: return "Full date"
        }
    }

    var pattern: String {
        switch self {
        case .weekdayDay: return "EEE d"
        case .weekdayShortDate: return "EEE, MMM d"
        case .monthDay: return "MMM d"
        case .dayOnly: return "d"
        case .fullDate: return "EEEE, MMMM d"
        }
    }

    func string(for date: Date) -> String {
        DateFormatting.string(pattern, date)
    }

    var sample: String { string(for: Date()) }
}

enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case menuBar
    case calendarLayout
    case calendars
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .menuBar: return "Menu Bar"
        case .calendarLayout: return "Calendar"
        case .calendars: return "Calendars"
        case .about: return "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.fill"
        case .menuBar: return "menubar.rectangle"
        case .calendarLayout: return "calendar"
        case .calendars: return "list.bullet.rectangle.fill"
        case .about: return "info.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .general: return .gray
        case .menuBar: return .blue
        case .calendarLayout: return .orange
        case .calendars: return .green
        case .about: return .purple
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var menuBarFormat: MenuBarFormat {
        didSet { defaults.set(menuBarFormat.rawValue, forKey: Keys.menuBarFormat) }
    }
    @Published var showMenuBarIcon: Bool {
        didSet { defaults.set(showMenuBarIcon, forKey: Keys.showMenuBarIcon) }
    }
    @Published var menuBarPill: Bool {
        didSet { defaults.set(menuBarPill, forKey: Keys.menuBarPill) }
    }
    /// 1 = Sunday, 2 = Monday (Calendar weekday numbering)
    @Published var firstWeekday: Int {
        didSet { defaults.set(firstWeekday, forKey: Keys.firstWeekday) }
    }
    @Published var showWeekNumbers: Bool {
        didSet { defaults.set(showWeekNumbers, forKey: Keys.showWeekNumbers) }
    }
    @Published var highlightWeekends: Bool {
        didSet { defaults.set(highlightWeekends, forKey: Keys.highlightWeekends) }
    }
    @Published var showEventDots: Bool {
        didSet { defaults.set(showEventDots, forKey: Keys.showEventDots) }
    }
    @Published var showAgenda: Bool {
        didSet { defaults.set(showAgenda, forKey: Keys.showAgenda) }
    }
    @Published var launchAtLogin: Bool {
        didSet {
            defaults.set(launchAtLogin, forKey: Keys.launchAtLogin)
            syncLaunchAtLogin()
        }
    }

    private var syncingLaunchAtLogin = false

    var startWeekOnMonday: Bool {
        get { firstWeekday == 2 }
        set { firstWeekday = newValue ? 2 : 1 }
    }

    private enum Keys {
        static let menuBarFormat = "tonkotsu.menuBarFormat.v2"
        static let showMenuBarIcon = "tonkotsu.showMenuBarIcon"
        static let menuBarPill = "tonkotsu.menuBarPill"
        static let firstWeekday = "tonkotsu.firstWeekday"
        static let showWeekNumbers = "tonkotsu.showWeekNumbers"
        static let highlightWeekends = "tonkotsu.highlightWeekends"
        static let showEventDots = "tonkotsu.showEventDots"
        static let showAgenda = "tonkotsu.showAgenda"
        static let launchAtLogin = "tonkotsu.launchAtLogin"
    }

    init() {
        let storedFormat = defaults.string(forKey: Keys.menuBarFormat)
        menuBarFormat = storedFormat.flatMap(MenuBarFormat.init(rawValue:)) ?? .monthDay
        showMenuBarIcon = defaults.object(forKey: Keys.showMenuBarIcon) as? Bool ?? false
        menuBarPill = defaults.object(forKey: Keys.menuBarPill) as? Bool ?? true

        if let storedWeekday = defaults.object(forKey: Keys.firstWeekday) as? Int, (1...7).contains(storedWeekday) {
            firstWeekday = storedWeekday
        } else {
            // Follow the user's locale (Monday in most of Europe, Sunday in the US).
            let localeFirst = Calendar.current.firstWeekday
            firstWeekday = (localeFirst == 2) ? 2 : 1
        }

        showWeekNumbers = defaults.object(forKey: Keys.showWeekNumbers) as? Bool ?? false
        highlightWeekends = defaults.object(forKey: Keys.highlightWeekends) as? Bool ?? true
        showEventDots = defaults.object(forKey: Keys.showEventDots) as? Bool ?? true
        showAgenda = defaults.object(forKey: Keys.showAgenda) as? Bool ?? true
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func syncLaunchAtLogin() {
        guard !syncingLaunchAtLogin else { return }
        do {
            if launchAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // e.g. running unbundled from the build folder — revert quietly.
            _ = error
            syncingLaunchAtLogin = true
            launchAtLogin = SMAppService.mainApp.status == .enabled
            syncingLaunchAtLogin = false
            NSLog("Tonkotsu: launch-at-login failed: %@", error.localizedDescription)
        }
    }
}

// MARK: - Shared app state

@MainActor
final class AppState: ObservableObject {
    let settings = AppSettings()
    let calendarService = CalendarService()

    @Published var displayedMonth: Date
    @Published var selectedDate: Date
    @Published var monthDirection: Int = 1
    @Published var selectedSettingsSection: SettingsSection = .general
    /// Event whose detail card is shown to the left of the main panel.
    @Published var detailEvent: CalendarEventItem?
    /// Clicked agenda row's center Y (from the main panel's top).
    @Published var detailRowMidY: CGFloat = 340
    /// Measured height of the detail card's content (0 = not measured yet).
    @Published var detailMeasuredHeight: CGFloat = 0

    var currentDetailHeight: CGFloat {
        guard let event = detailEvent else { return 0 }
        if detailMeasuredHeight > 0 {
            return min(max(detailMeasuredHeight, 150), 560)
        }
        return EventDetailView.estimatedHeight(for: event)
    }

    private var cancellables = Set<AnyCancellable>()

    init() {
        let today = Date().startOfDay
        selectedDate = today
        displayedMonth = Calendar.current.firstDayOfMonth(today)

        // Reload events whenever layout-relevant settings change.
        settings.objectWillChange
            .sink { [weak self] _ in
                guard let self else { return }
                Task { @MainActor in self.reloadEvents() }
            }
            .store(in: &cancellables)

        calendarService.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    func reloadEvents() {
        let cal = Calendar.current
        let extra = (start: selectedDate.startOfDay, end: cal.adding(days: 62, to: selectedDate.startOfDay))
        calendarService.loadEvents(forMonth: displayedMonth, firstWeekday: settings.firstWeekday, covering: extra)
    }

    /// The first `maxGroups` days that actually have events, scanning
    /// forward from `from` (empty days are skipped).
    func upcomingGroups(from date: Date, scanDays: Int = 62, maxGroups: Int = 3) -> [(day: Date, events: [CalendarEventItem])] {
        let cal = Calendar.current
        var groups: [(day: Date, events: [CalendarEventItem])] = []
        var cursor = date.startOfDay
        for _ in 0..<scanDays {
            let items = events(on: cursor)
            if !items.isEmpty {
                groups.append((cursor, items))
                if groups.count >= maxGroups { break }
            }
            cursor = cal.adding(days: 1, to: cursor)
        }
        return groups
    }

    /// Estimated height of the agenda content (first estimate before the
    /// view measures the real content height).
    func estimatedAgendaHeight(from date: Date? = nil) -> CGFloat {
        let groups = upcomingGroups(from: date ?? selectedDate)
        var height: CGFloat = calendarService.isDemoMode ? 24 : 0 // demo header row + spacing
        for (index, group) in groups.enumerated() {
            if index > 0 { height += 8 } // LazyVStack spacing
            height += 20 // day header + spacing
            height += CGFloat(group.events.count) * 36
            height += CGFloat(max(0, group.events.count - 1)) * 2
        }
        if groups.isEmpty { height += 88 }
        return min(max(height, 88), 400)
    }

    func changeMonth(by offset: Int) {
        monthDirection = offset >= 0 ? 1 : -1
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            displayedMonth = Calendar.current.adding(months: offset, to: displayedMonth)
        }
        reloadEvents()
    }

    func goToday(animating: Bool = true) {
        let today = Date().startOfDay
        monthDirection = Calendar.current.firstDayOfMonth(today) >= Calendar.current.firstDayOfMonth(displayedMonth) ? 1 : -1
        let apply = {
            self.selectedDate = today
            self.displayedMonth = Calendar.current.firstDayOfMonth(today)
        }
        if animating { withAnimation(.spring(response: 0.42, dampingFraction: 0.86), apply) } else { apply() }
        reloadEvents()
    }

    func select(_ date: Date) {
        let day = date.startOfDay
        selectedDate = day
        let month = Calendar.current.firstDayOfMonth(day)
        if month != Calendar.current.firstDayOfMonth(displayedMonth) {
            monthDirection = month > displayedMonth ? 1 : -1
            withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                displayedMonth = month
            }
            reloadEvents()
        }
    }

    func moveSelection(byDays days: Int) {
        select(Calendar.current.adding(days: days, to: selectedDate))
    }

    func events(on date: Date) -> [CalendarEventItem] {
        calendarService.events(on: date)
    }

    func openDateInCalendar(_ date: Date) {
        // ical:// URL understood by Calendar.app: ical://yyyyMMddTHHmmss
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd'T'HHmmss"
        let stamp = f.string(from: date)
        if let url = URL(string: "ical://\(stamp)") {
            NSWorkspace.shared.open(url)
        }
    }

    func openEvent(_ event: CalendarEventItem) {
        if let url = event.url {
            NSWorkspace.shared.open(url)
        } else {
            openDateInCalendar(event.startDate)
        }
    }
}

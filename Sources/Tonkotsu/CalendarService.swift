import Foundation
import SwiftUI
import EventKit

@MainActor
final class CalendarService: ObservableObject {

    @Published private(set) var authorizationStatus: EKAuthorizationStatus
    @Published private(set) var calendars: [EKCalendar] = []
    @Published private(set) var eventsByDay: [Date: [CalendarEventItem]] = [:]
    @Published var hiddenCalendarIDs: Set<String> {
        didSet { UserDefaults.standard.set(Array(hiddenCalendarIDs), forKey: Self.hiddenKey) }
    }
    @Published private(set) var isDemoMode: Bool

    private let store = EKEventStore()
    private static let hiddenKey = "tonkotsu.hiddenCalendarIDs"

    init() {
        authorizationStatus = EKEventStore.authorizationStatus(for: .event)
        hiddenCalendarIDs = Set(UserDefaults.standard.stringArray(forKey: Self.hiddenKey) ?? [])
        let args = ProcessInfo.processInfo.arguments
        let envDemo = ProcessInfo.processInfo.environment["TONKOTSU_DEMO"] == "1"
        isDemoMode = args.contains("--demo") || envDemo
        if !isDemoMode {
            refreshCalendars()
        }
    }

    var isAuthorized: Bool {
        authorizationStatus == .fullAccess || authorizationStatus == .writeOnly
    }

    var visibleCalendars: [EKCalendar] {
        calendars.filter { !hiddenCalendarIDs.contains($0.calendarIdentifier) }
    }

    var calendarListItems: [CalendarListItem] {
        if isDemoMode { return Self.demoCalendars.map { demo in CalendarListItem(id: demo.id, title: demo.title, color: demo.color, isVisible: !hiddenCalendarIDs.contains(demo.id)) } }
        return calendars.map {
            CalendarListItem(id: $0.calendarIdentifier, title: $0.title, color: RGBColor(nsColor: NSColor(cgColor: $0.cgColor) ?? .systemBlue), isVisible: !hiddenCalendarIDs.contains($0.calendarIdentifier))
        }
    }

    func setCalendarVisible(_ id: String, visible: Bool) {
        if visible { hiddenCalendarIDs.remove(id) } else { hiddenCalendarIDs.insert(id) }
    }

    // MARK: - Access

    func requestAccessIfNeeded() {
        guard authorizationStatus == .notDetermined, !isDemoMode else { return }
        Task { await requestAccess() }
    }

    func requestAccess() async {
        do {
            let granted = try await store.requestFullAccessToEvents()
            authorizationStatus = EKEventStore.authorizationStatus(for: .event)
            if granted {
                isDemoMode = false
                refreshCalendars()
            }
        } catch {
            authorizationStatus = EKEventStore.authorizationStatus(for: .event)
            NSLog("Tonkotsu: calendar access failed: %@", error.localizedDescription)
        }
    }

    func refreshAuthorization() {
        authorizationStatus = EKEventStore.authorizationStatus(for: .event)
        if isAuthorized && !isDemoMode { refreshCalendars() }
    }

    func refreshCalendars() {
        guard isAuthorized else { calendars = []; return }
        calendars = store.calendars(for: .event).sorted {
            $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
    }

    // MARK: - Events

    func events(on date: Date) -> [CalendarEventItem] {
        let day = date.startOfDay
        let items = (eventsByDay[day] ?? []).filter { !hiddenCalendarIDs.contains($0.calendarID) }
        return items.sorted { a, b in
            if a.isAllDay != b.isAllDay { return a.isAllDay }
            return a.startDate < b.startDate
        }
    }

    func loadEvents(forMonth month: Date, firstWeekday: Int, covering extra: (start: Date, end: Date)? = nil) {
        var range = MonthGrid.gridRange(forMonth: month, firstWeekday: firstWeekday)
        if let extra {
            range = (min(range.start, extra.start.startOfDay), max(range.end, extra.end))
        }
        if isDemoMode {
            eventsByDay = Self.demoEventsByDay(covering: range)
            return
        }
        refreshAuthorization()
        guard isAuthorized else { eventsByDay = [:]; return }
        if calendars.isEmpty { refreshCalendars() }
        guard !visibleCalendars.isEmpty else { eventsByDay = [:]; return }

        let predicate = store.predicateForEvents(withStart: range.start, end: range.end, calendars: visibleCalendars)
        let fetched = store.events(matching: predicate)

        var byDay: [Date: [CalendarEventItem]] = [:]
        let cal = Calendar.current
        for event in fetched {
            guard let start = event.startDate, let end = event.endDate else { continue }

            let attendees: [EventAttendee] = (event.attendees ?? []).map { att in
                let urlString = att.url.absoluteString
                let email = urlString.hasPrefix("mailto:")
                    ? String(urlString.dropFirst("mailto:".count))
                    : nil
                let status: String
                switch att.participantStatus {
                case .accepted: status = "accepted"
                case .declined: status = "declined"
                case .tentative: status = "tentative"
                case .pending: status = "pending"
                default: status = "unknown"
                }
                return EventAttendee(
                    id: email ?? att.name ?? UUID().uuidString,
                    name: att.name ?? email ?? String(localized: "Unknown"),
                    status: status,
                    isOrganizer: att.participantRole == .chair
                )
            }
            let organizerURLString = event.organizer?.url.absoluteString ?? ""
            let organizerEmail = organizerURLString.hasPrefix("mailto:")
                ? String(organizerURLString.dropFirst("mailto:".count))
                : nil
            let organizerName = event.organizer?.name ?? organizerEmail

            let eventStatus: String? = switch event.status {
            case .tentative: "Tentative"
            default: nil
            }

            var recurrenceText: String?
            if let rule = event.recurrenceRules?.first {
                let (singular, plural): (String, String) = switch rule.frequency {
                case .daily: ("day", "days")
                case .weekly: ("week", "weeks")
                case .monthly: ("month", "months")
                case .yearly: ("year", "years")
                @unknown default: ("", "")
                }
                if rule.interval > 1 {
                    recurrenceText = "Every \(rule.interval) \(plural)"
                } else if !singular.isEmpty {
                    recurrenceText = "Every \(singular)"
                }
                if let endDate = rule.recurrenceEnd?.endDate, var text = recurrenceText {
                    text += " · until \(DateFormatting.shortDate.string(from: endDate))"
                    recurrenceText = text
                }
            }

            var alarmText: String?
            if let offset = event.alarms?.first?.relativeOffset {
                let magnitude = abs(offset)
                let phrase: String
                if magnitude < 60 {
                    phrase = "\(Int(magnitude)) seconds"
                } else if magnitude < 3600 {
                    phrase = "\(Int(magnitude / 60)) minutes"
                } else {
                    phrase = "\(Int(magnitude / 3600)) hours"
                }
                alarmText = offset <= 0 ? "\(phrase) before" : "\(phrase) after"
                if offset == 0 { alarmText = String(localized: "At time of event") }
            }

            let item = CalendarEventItem(
                id: event.eventIdentifier ?? UUID().uuidString,
                title: event.title?.isEmpty == false ? event.title! : String(localized: "Untitled event"),
                startDate: start,
                endDate: end,
                isAllDay: event.isAllDay,
                location: event.location,
                notes: event.notes,
                url: event.url,
                calendarID: event.calendar.calendarIdentifier,
                calendarTitle: event.calendar.title,
                calendarColor: RGBColor(nsColor: NSColor(cgColor: event.calendar.cgColor) ?? .systemBlue),
                attendees: attendees,
                organizerName: organizerName,
                organizerEmail: organizerEmail,
                eventStatus: eventStatus,
                recurrenceText: recurrenceText,
                alarmText: alarmText
            )
            // Expand multi-day events across every day they touch (end is exclusive at midnight).
            var cursor = cal.startOfDay(for: start)
            let lastDay = cal.startOfDay(for: end == cal.startOfDay(for: end) && end > start ? cal.adding(days: -1, to: end) : end)
            var safety = 0
            while cursor <= lastDay && safety < 62 {
                byDay[cursor, default: []].append(item)
                cursor = cal.adding(days: 1, to: cursor)
                safety += 1
            }
        }
        eventsByDay = byDay
    }

    // MARK: - Demo data (no calendar access / empty calendar, or --demo)

    struct DemoCalendar {
        var id: String
        var title: String
        var color: RGBColor
    }

    static let demoCalendars: [DemoCalendar] = [
        DemoCalendar(id: "demo.work", title: "Work", color: RGBColor(hex: 0x3B82F6)),
        DemoCalendar(id: "demo.personal", title: "Personal", color: RGBColor(hex: 0x22C55E)),
        DemoCalendar(id: "demo.health", title: "Health", color: RGBColor(hex: 0xEC4899)),
        DemoCalendar(id: "demo.travel", title: "Travel", color: RGBColor(hex: 0xF59E0B)),
    ]

    private static func demoCalendar(_ id: String) -> DemoCalendar {
        demoCalendars.first { $0.id == id } ?? demoCalendars[0]
    }

    private static func date(daysFromToday: Int, hour: Int, minute: Int = 0) -> Date {
        let base = Calendar.current.adding(days: daysFromToday, to: Date().startOfDay)
        return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: base) ?? base
    }

    static func demoEventsByDay(covering range: (start: Date, end: Date)) -> [Date: [CalendarEventItem]] {
        // (dayOffset, startHour, startMinute, durationMinutes, allDay, title, location, calendarID)
        let specs: [(Int, Int, Int, Int, Bool, String, String?, String)] = [
            (0, 0, 0, 0, true, "Sprint demo day", nil, "demo.work"),
            (0, 9, 30, 60, false, "Design review — Liquid Glass", "Studio 2", "demo.work"),
            (0, 13, 0, 45, false, "Dentist", "Nişantaşı Clinic", "demo.health"),
            (0, 18, 30, 60, false, "Run — 5K easy", "Moda Park", "demo.health"),
            (-1, 10, 0, 90, false, "Weekly sync", "Zoom", "demo.work"),
            (-1, 19, 0, 60, false, "Turkish lesson", nil, "demo.personal"),
            (-2, 0, 0, 0, true, "Dad's birthday", nil, "demo.personal"),
            (-3, 12, 30, 60, false, "Lunch with Ece", "Karaköy Lokantası", "demo.personal"),
            (-4, 8, 0, 30, false, "Morning pages", nil, "demo.personal"),
            (-6, 17, 0, 120, false, "Workshop: SwiftUI Glass", "Apple Store Zorlu", "demo.work"),
            (-8, 9, 0, 60, false, "1:1 with manager", nil, "demo.work"),
            (-11, 0, 0, 0, true, "Conference abroad", nil, "demo.travel"),
            (1, 11, 0, 60, false, "Product planning", "Office — Room A", "demo.work"),
            (1, 20, 0, 90, false, "Cinema: new A24 film", "Kadıköy Rexx", "demo.personal"),
            (2, 7, 30, 30, false, "Swim", "Pool", "demo.health"),
            (2, 15, 0, 45, false, "Call with landlord", nil, "demo.personal"),
            (3, 9, 30, 120, false, "Deep work block", nil, "demo.work"),
            (4, 0, 0, 0, true, "Flight to Berlin", nil, "demo.travel"),
            (4, 6, 15, 180, false, "Flight TK1723 → Berlin", "IST Airport", "demo.travel"),
            (5, 18, 0, 60, false, "Dinner with Jonas", "Kreuzberg", "demo.personal"),
            (7, 10, 0, 60, false, "Team retro", nil, "demo.work"),
            (9, 19, 30, 75, false, "Concert — live jazz", "Zorlu PSM", "demo.personal"),
            (12, 12, 0, 60, false, "Lunch with Ece", "Karaköy Lokantası", "demo.personal"),
            (14, 9, 0, 90, false, "Sprint planning", "Office — Room B", "demo.work"),
            (16, 0, 0, 0, true, "Anniversary", nil, "demo.personal"),
            (18, 17, 30, 60, false, "Yoga", "Studio", "demo.health"),
            (-14, 13, 0, 60, false, "Portfolio shoot", "Galata", "demo.personal"),
            (-18, 0, 0, 0, true, "Tax deadline", nil, "demo.work"),
            (21, 11, 0, 60, false, "Dentist follow-up", nil, "demo.health"),
        ]

        var byDay: [Date: [CalendarEventItem]] = [:]
        for spec in specs {
            let cal = demoCalendar(spec.7)
            let start = spec.4 ? date(daysFromToday: spec.0, hour: 0) : date(daysFromToday: spec.0, hour: spec.1, minute: spec.2)
            let end = spec.4 ? date(daysFromToday: spec.0 + 1, hour: 0) : start.addingTimeInterval(TimeInterval(spec.3 * 60))

            // Richer demo details for the event detail panel.
            var demoAttendees: [EventAttendee] = []
            var demoNotes: String?
            var demoOrganizer: String?
            var demoRecurrence: String?
            var demoAlarm: String?
            if spec.5.contains("Design review") {
                demoAttendees = [
                    EventAttendee(id: "deniz", name: "Deniz Yilmaz", status: "accepted"),
                    EventAttendee(id: "mert", name: "Mert Kaya", status: "tentative"),
                    EventAttendee(id: "zeynep", name: "Zeynep Arslan", status: "pending"),
                ]
                demoOrganizer = "Deniz Yilmaz"
                demoAlarm = "10 minutes before"
                demoNotes = "Walk through the Liquid Glass prototypes and pick a direction.\nJoin: https://meet.google.com/demo-design-review"
            } else if spec.5.contains("Weekly sync") {
                demoAttendees = [
                    EventAttendee(id: "ece", name: "Ece Demir", status: "accepted"),
                    EventAttendee(id: "kaan", name: "Kaan Oz", status: "accepted"),
                    EventAttendee(id: "lena", name: "Lena Fischer", status: "pending"),
                ]
                demoOrganizer = "Ece Demir"
                demoRecurrence = "Every week"
                demoAlarm = "10 minutes before"
            } else if spec.5.contains("Lunch with Ece") {
                demoAttendees = [EventAttendee(id: "ece", name: "Ece Demir", status: "accepted")]
            } else if spec.5.contains("Sprint demo") {
                demoAttendees = [
                    EventAttendee(id: "deniz", name: "Deniz Yilmaz", status: "accepted"),
                    EventAttendee(id: "mert", name: "Mert Kaya", status: "accepted"),
                    EventAttendee(id: "zeynep", name: "Zeynep Arslan", status: "tentative"),
                ]
            } else if spec.5.contains("Product planning") {
                demoAttendees = [
                    EventAttendee(id: "mert", name: "Mert Kaya", status: "accepted"),
                    EventAttendee(id: "deniz", name: "Deniz Yilmaz", status: "pending"),
                ]
                demoOrganizer = "Mert Kaya"
            }

            let item = CalendarEventItem(
                id: "demo.\(spec.0).\(spec.5)",
                title: spec.5,
                startDate: start,
                endDate: end,
                isAllDay: spec.4,
                location: spec.6,
                notes: demoNotes,
                url: nil,
                calendarID: cal.id,
                calendarTitle: cal.title,
                calendarColor: cal.color,
                attendees: demoAttendees,
                organizerName: demoOrganizer,
                recurrenceText: demoRecurrence,
                alarmText: demoAlarm
            )
            var day = start.startOfDay
            let last = spec.4 ? start.startOfDay : end.startOfDay
            var safety = 0
            while day <= last && safety < 7 {
                if day >= range.start && day < range.end {
                    byDay[day, default: []].append(item)
                }
                day = Calendar.current.adding(days: 1, to: day)
                safety += 1
            }
        }
        return byDay
    }
}

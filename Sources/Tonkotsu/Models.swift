import Foundation
import SwiftUI
import AppKit

// MARK: - Calendar event model

struct RGBColor: Hashable, Codable {
    var r: Double
    var g: Double
    var b: Double

    var color: Color { Color(red: r, green: g, blue: b) }
    var nsColor: NSColor { NSColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: 1) }

    init(r: Double, g: Double, b: Double) {
        self.r = r; self.g = g; self.b = b
    }

    init(nsColor: NSColor) {
        let rgb = nsColor.usingColorSpace(.sRGB) ?? nsColor
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        rgb.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        r = Double(red); g = Double(green); b = Double(blue)
    }

    init(hex: UInt32) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }
}

struct EventAttendee: Identifiable, Hashable {
    var id: String
    var name: String
    /// accepted / declined / tentative / pending / unknown
    var status: String
    var isOrganizer: Bool = false
}

struct CalendarEventItem: Identifiable, Hashable {
    var id: String
    var title: String
    var startDate: Date
    var endDate: Date
    var isAllDay: Bool
    var location: String?
    var notes: String?
    var url: URL?
    var calendarID: String
    var calendarTitle: String
    var calendarColor: RGBColor
    var attendees: [EventAttendee] = []
    var organizerName: String?
    var organizerEmail: String?
    var eventStatus: String?
    var recurrenceText: String?
    var alarmText: String?

    var isOngoingNow: Bool {
        let now = Date()
        return !isAllDay && startDate <= now && endDate > now
    }

    var timeText: String {
        if isAllDay { return String(localized: "All day") }
        let sameDay = Calendar.current.isDate(startDate, inSameDayAs: endDate)
        let start = DateFormatting.time.string(from: startDate)
        if sameDay {
            return "\(start) – \(DateFormatting.time.string(from: endDate))"
        }
        return "\(DateFormatting.shortDate.string(from: startDate)), \(start) – \(DateFormatting.shortDate.string(from: endDate)), \(DateFormatting.time.string(from: endDate))"
    }

    var accessibilityText: String {
        var parts = [title, timeText]
        if let location, !location.isEmpty { parts.append(location) }
        parts.append(calendarTitle)
        return parts.joined(separator: ", ")
    }
}

struct CalendarListItem: Identifiable, Hashable {
    var id: String
    var title: String
    var color: RGBColor
    var isVisible: Bool
}

// MARK: - Date helpers

enum DateFormatting {
    static let time: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .none
        f.timeStyle = .short
        return f
    }()
    static let shortDate: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d"
        return f
    }()
    static func string(_ format: String, _ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = format
        return f.string(from: date)
    }
}

extension Calendar {
    func startOfDay(_ date: Date) -> Date { startOfDay(for: date) }

    func firstDayOfMonth(_ date: Date) -> Date {
        let comps = dateComponents([.year, .month], from: date)
        return self.date(from: comps) ?? startOfDay(date)
    }

    func adding(days: Int, to date: Date) -> Date {
        self.date(byAdding: .day, value: days, to: date) ?? date
    }

    func adding(months: Int, to date: Date) -> Date {
        self.date(byAdding: .month, value: months, to: date) ?? date
    }
}

extension Date {
    var startOfDay: Date { Calendar.current.startOfDay(for: self) }
    var isToday: Bool { Calendar.current.isDateInToday(self) }
    var weekdayComponent: Int { Calendar.current.component(.weekday, from: self) } // 1 = Sunday
    var isWeekend: Bool { weekdayComponent == 1 || weekdayComponent == 7 }
}

// MARK: - Month grid

struct DayCell: Identifiable, Hashable {
    var date: Date
    var isCurrentMonth: Bool
    var id: Date { date }
}

enum MonthGrid {
    /// Always 42 days (6 rows) so the panel keeps a stable height between months.
    static func days(forMonth month: Date, firstWeekday: Int) -> [DayCell] {
        let cal = Calendar.current
        let first = cal.firstDayOfMonth(month)
        let weekday = cal.component(.weekday, from: first) // 1...7, Sun = 1
        let offset = (weekday - firstWeekday + 7) % 7
        let gridStart = cal.adding(days: -offset, to: first)
        return (0..<42).map { i in
            let d = cal.adding(days: i, to: gridStart)
            return DayCell(date: d, isCurrentMonth: cal.component(.month, from: d) == cal.component(.month, from: first))
        }
    }

    static func gridRange(forMonth month: Date, firstWeekday: Int) -> (start: Date, end: Date) {
        let days = self.days(forMonth: month, firstWeekday: firstWeekday)
        guard let first = days.first?.date, let last = days.last?.date else { return (month, month) }
        let cal = Calendar.current
        return (first, cal.adding(days: 1, to: last))
    }

    static func rows(forMonth month: Date, firstWeekday: Int) -> [[DayCell]] {
        let days = self.days(forMonth: month, firstWeekday: firstWeekday)
        return stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<$0 + 7]) }
    }

    static func weekdaySymbols(firstWeekday: Int) -> [String] {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols // Sun first
        var ordered: [String] = []
        for i in 0..<7 {
            let idx = (firstWeekday - 1 + i) % 7
            if idx < symbols.count { ordered.append(symbols[idx]) }
        }
        return ordered
    }
}

// MARK: - Layout constants for the popover panel

enum PanelLayout {
    static let width: CGFloat = 288
    /// Panel height: fixed sections (256pt) + agenda content height,
    /// clamped so the agenda scrolls instead of growing without bound.
    static func height(showAgenda: Bool, agendaHeight: CGFloat = 200) -> CGFloat {
        showAgenda ? 256 + min(max(agendaHeight, 88), 400) : 248
    }

    struct DetailLayout {
        var topOffset: CGFloat
        var totalHeight: CGFloat
        var arrowOffset: CGFloat
    }

    /// Layout for the detail card shown to the left of the main panel:
    /// its arrow should land on the clicked row (72pt below the card top
    /// when possible), clamped so the card stays near the main panel.
    static func detailLayout(detailHeight: CGFloat, rowMidY: CGFloat, mainHeight: CGFloat) -> DetailLayout {
        let desiredTop = rowMidY - 72
        let maxTop = max(0, mainHeight + 80 - detailHeight)
        let top = min(max(desiredTop, 0), maxTop)
        return DetailLayout(
            topOffset: top,
            totalHeight: max(mainHeight, top + detailHeight),
            arrowOffset: max(12, rowMidY - top)
        )
    }
}

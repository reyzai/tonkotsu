import SwiftUI
import AppKit

// MARK: - Popover (compact, single Liquid Glass panel)

struct PanelView: View {
    @ObservedObject var state: AppState
    @ObservedObject var settings: AppSettings
    @ObservedObject var calendarService: CalendarService
    @ObservedObject var controller: PanelController
    @State private var measuredAgendaHeight: CGFloat = 0
    @State private var rowFrames: [String: CGRect] = [:]

    init(state: AppState, controller: PanelController) {
        self.state = state
        self.controller = controller
        _settings = ObservedObject(wrappedValue: state.settings)
        _calendarService = ObservedObject(wrappedValue: state.calendarService)
    }

    /// Agenda height: measured content height when available, else estimate.
    private var agendaDisplayHeight: CGFloat {
        let demoExtra: CGFloat = calendarService.isDemoMode ? 24 : 0
        if measuredAgendaHeight > 0 {
            return min(measuredAgendaHeight + demoExtra, 400)
        }
        return state.estimatedAgendaHeight()
    }

    private var isCurrentMonthDisplayed: Bool {
        Calendar.current.isDate(Calendar.current.firstDayOfMonth(state.displayedMonth), equalTo: Date(), toGranularity: .month)
    }

    private var detailLayout: PanelLayout.DetailLayout? {
        guard state.detailEvent != nil else { return nil }
        let mainHeight = PanelLayout.height(showAgenda: settings.showAgenda, agendaHeight: agendaDisplayHeight)
        return PanelLayout.detailLayout(
            detailHeight: state.currentDetailHeight,
            rowMidY: state.detailRowMidY,
            mainHeight: mainHeight
        )
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            if let event = state.detailEvent, let layout = detailLayout {
                EventDetailView(
                    state: state,
                    event: event,
                    controller: controller,
                    panelHeight: state.currentDetailHeight,
                    arrowOffset: layout.arrowOffset,
                    measuredHeight: $state.detailMeasuredHeight
                )
                .padding(.top, layout.topOffset)
            }
            mainPanel
        }
        // Pinned to the window's top edge. The zero minimums matter: without them
        // content taller than the window is centred, which shifts the header.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topTrailing)
        .onChange(of: settings.showAgenda) { _, _ in
            withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                controller.resize(animated: true)
            }
        }
        .onChange(of: agendaDisplayHeight) { _, newHeight in
            // The glass resizes at once, so the window has to as well: while the
            // two sizes differ, the whole panel visibly drifts.
            controller.resize(toAgendaHeight: newHeight, animated: false)
        }
        .onChange(of: state.detailMeasuredHeight) { _, newHeight in
            if ProcessInfo.processInfo.environment["TONKOTSU_DEBUG"] == "1" {
                NSLog("Tonkotsu detailMeasuredHeight=%@ panelSize=%@", NSNumber(value: Double(newHeight)), NSStringFromSize(controller.currentPanelSize()))
            }
            controller.resize(animated: false)
        }
        .onChange(of: settings.firstWeekday) { _, _ in state.reloadEvents() }
        .onPreferenceChange(EventRowFramePreferenceKey.self) { rowFrames = $0 }
        .onChange(of: state.selectedDate) { _, _ in
            controller.hideDetail(animated: true)
            state.reloadEvents()
        }
        .onAppear { state.reloadEvents() }
    }

    private var mainPanel: some View {
        VStack(spacing: 6) {
            headerBar
            calendarSection
            if settings.showAgenda {
                Divider()
                agendaSection
            }
            footerBar
        }
        .padding(10)
        .coordinateSpace(name: "panelFrame")
        .frame(width: PanelLayout.width, height: PanelLayout.height(showAgenda: settings.showAgenda, agendaHeight: agendaDisplayHeight), alignment: .top)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: Header

    private var headerBar: some View {
        HStack(spacing: 8) {
            Text(DateFormatting.string("MMM yyyy", state.displayedMonth))
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .lineLimit(1)

            Spacer()

            HStack(spacing: 2) {
                Button { state.changeMonth(by: -1) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Previous month (←)")

                Button { state.goToday() } label: {
                    Circle()
                        .fill(state.selectedDate.isToday && isCurrentMonthDisplayed ? Color.accentColor : Color.secondary)
                        .frame(width: 5, height: 5)
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Today (R)")

                Button { state.changeMonth(by: 1) } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Next month (→)")
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .glassEffect(.regular.interactive(), in: Capsule())
        }
        .frame(height: 24)
    }

    // MARK: Calendar

    private var calendarSection: some View {
        ZStack {
            CalendarGridView(state: state, settings: settings)
                .id(state.monthKey)
                .transition(.asymmetric(
                    insertion: .move(edge: state.monthDirection >= 0 ? .trailing : .leading).combined(with: .opacity),
                    removal: .move(edge: state.monthDirection >= 0 ? .leading : .trailing).combined(with: .opacity)
                ))
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 22)
                .onEnded { value in
                    if value.translation.width < -44 {
                        state.changeMonth(by: 1)
                    } else if value.translation.width > 44 {
                        state.changeMonth(by: -1)
                    }
                }
        )
        .help("Swipe or use ← / → to change month · Double-click a day to open it in Calendar")
    }

    // MARK: Agenda (upcoming, grouped by day)

    private var upcomingGroups: [(day: Date, events: [CalendarEventItem])] {
        state.upcomingGroups(from: state.selectedDate)
    }

    private var agendaSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            if calendarService.isDemoMode {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.orange)
                    Text("Demo events")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.orange)
                    Spacer()
                    Text("Upcoming")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if upcomingGroups.isEmpty {
                        EmptyAgendaView(isDemo: calendarService.isDemoMode)
                    } else {
                        ForEach(upcomingGroups, id: \.day) { group in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text(groupTitle(for: group.day))
                                        .font(.system(size: 12, weight: .semibold))
                                    Spacer()
                                    Text(DateFormatting.string("MMM d", group.day))
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.secondary)
                                }
                                ForEach(group.events) { event in
                                    EventRow(event: event) {
                                        controller.showDetail(
                                            event: event,
                                            rowMidFromPanelTop: rowFrames[event.id]?.midY ?? 340
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
                .onGeometryChange(for: CGFloat.self) { geo in
                    geo.size.height
                } action: { newHeight in
                    if abs(newHeight - measuredAgendaHeight) > 1 {
                        measuredAgendaHeight = newHeight
                    }
                }
            }
            .frame(height: max(0, agendaDisplayHeight - (calendarService.isDemoMode ? 24 : 0)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func groupTitle(for day: Date) -> String {
        let cal = Calendar.current
        if day.isToday { return "Today" }
        if cal.isDateInTomorrow(day) { return "Tomorrow" }
        return DateFormatting.string("EEEE", day)
    }

    // MARK: Footer icon row

    private var footerBar: some View {
        HStack(spacing: 14) {
            Button { state.openDateInCalendar(state.selectedDate) } label: {
                Image(systemName: "plus")
            }
            .help("Open selected day in Calendar.app")

            Spacer()

            Button { controller.togglePinned() } label: {
                Image(systemName: controller.isPinned ? "pin.fill" : "pin")
                    .foregroundStyle(controller.isPinned ? Color.accentColor : Color.secondary)
            }
            .help(controller.isPinned ? "Unpin panel" : "Keep panel open (pin)")

            Button { state.openDateInCalendar(Date()) } label: {
                Image(systemName: "calendar")
            }
            .help("Open today in Calendar.app")

            if !calendarService.isAuthorized && !calendarService.isDemoMode {
                Button { controller.openSettings(.calendars) } label: {
                    Image(systemName: "calendar.badge.exclamationmark")
                        .foregroundStyle(.orange)
                }
                .help("Calendar access is off — open Settings")
            }

            Button { controller.openSettings(.general) } label: {
                Image(systemName: "gearshape")
            }
            .help("Tonkotsu Settings (⌘,)")
        }
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(.secondary)
        .buttonStyle(.plain)
        .frame(height: 20)
    }
}

private extension AppState {
    var monthKey: Int {
        let comps = Calendar.current.dateComponents([.month, .year], from: displayedMonth)
        return (comps.year ?? 0) * 100 + (comps.month ?? 0)
    }
}

// MARK: - Month grid

struct CalendarGridView: View {
    @ObservedObject var state: AppState
    @ObservedObject var settings: AppSettings

    private var rows: [[DayCell]] {
        MonthGrid.rows(forMonth: state.displayedMonth, firstWeekday: settings.firstWeekday)
    }

    var body: some View {
        VStack(spacing: 1) {
            weekdayHeader
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 1) {
                    if settings.showWeekNumbers, let first = row.first {
                        Text("\(Calendar.current.component(.weekOfYear, from: first.date))")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .frame(width: 18)
                    }
                    ForEach(row) { cell in
                        DayCellView(
                            cell: cell,
                            isSelected: Calendar.current.isDate(cell.date, inSameDayAs: state.selectedDate),
                            events: state.events(on: cell.date),
                            showDots: settings.showEventDots,
                            highlightWeekends: settings.highlightWeekends,
                            select: { state.select(cell.date) },
                            openInCalendar: { state.openDateInCalendar(cell.date) }
                        )
                    }
                }
            }
        }
    }

    private var weekdayHeader: some View {
        HStack(spacing: 1) {
            if settings.showWeekNumbers {
                Text("#")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 18)
            }
            ForEach(Array(MonthGrid.weekdaySymbols(firstWeekday: settings.firstWeekday).enumerated()), id: \.offset) { _, symbol in
                Text(symbol.uppercased())
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 3)
    }
}

struct DayCellView: View {
    var cell: DayCell
    var isSelected: Bool
    var events: [CalendarEventItem]
    var showDots: Bool
    var highlightWeekends: Bool
    var select: () -> Void
    var openInCalendar: () -> Void

    @State private var isHovered = false

    private var isToday: Bool { cell.date.isToday }

    private var dotColors: [RGBColor] {
        var seen: [String] = []
        var colors: [RGBColor] = []
        for event in events where !seen.contains(event.calendarID) {
            seen.append(event.calendarID)
            colors.append(event.calendarColor)
            if colors.count == 2 { break }
        }
        return colors
    }

    var body: some View {
        Button(action: select) {
            ZStack {
                if highlightWeekends && cell.date.isWeekend && !isSelected {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.018))
                }
                if isSelected {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .glassEffect(.regular.tint(Color.accentColor.opacity(0.9)).interactive(), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                }
                if isToday && !isSelected {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.9), lineWidth: 1.4)
                }

                VStack(spacing: 1.5) {
                    Text("\(Calendar.current.component(.day, from: cell.date))")
                        .font(.system(size: 11.5, weight: (isToday || isSelected) ? .bold : .regular, design: .rounded))
                        .foregroundStyle(foregroundColor)
                    if showDots {
                        HStack(spacing: 2) {
                            ForEach(Array(dotColors.enumerated()), id: \.offset) { _, color in
                                Circle()
                                    .fill(color.color)
                                    .frame(width: 3, height: 3)
                            }
                        }
                        .frame(height: 3)
                        .opacity(dotColors.isEmpty ? 0 : 1)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 24)
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .animation(.spring(response: 0.3, dampingFraction: 0.78), value: isSelected)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture(count: 2).onEnded { openInCalendar() })
        .onHover { isHovered = $0 }
        .accessibilityLabel(DateFormatting.string("EEEE, MMMM d, yyyy", cell.date))
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var foregroundColor: Color {
        if isSelected { return .white }
        if !cell.isCurrentMonth { return Color.secondary.opacity(0.45) }
        if isToday { return Color.accentColor }
        return Color.primary
    }

    private var accessibilityValue: String {
        var parts: [String] = []
        if isToday { parts.append("Today") }
        if isSelected { parts.append("Selected") }
        if !events.isEmpty { parts.append("\(events.count) event\(events.count == 1 ? "" : "s")") }
        return parts.joined(separator: ", ")
    }
}

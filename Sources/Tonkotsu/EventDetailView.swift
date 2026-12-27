import SwiftUI
import AppKit

/// Rounded-rectangle card with a right-pointing spike (its tail),
/// used as one continuous glass shape so the arrow blends seamlessly
/// into the card instead of looking like a separate piece.
struct DetailCardShape: Shape {
    var arrowY: CGFloat // spike center, from the rect's top
    var spikeWidth: CGFloat = 12
    var spikeHalfHeight: CGFloat = 13
    var cornerRadius: CGFloat = 20

    func path(in rect: CGRect) -> Path {
        let card = CGRect(x: rect.minX, y: rect.minY, width: rect.width - spikeWidth, height: rect.height)
        let r = min(cornerRadius, min(card.width, card.height) / 2)
        let centerY = min(
            max(arrowY, rect.minY + r + spikeHalfHeight + 2),
            rect.maxY - r - spikeHalfHeight - 2
        )
        var p = Path()
        p.move(to: CGPoint(x: card.minX + r, y: card.minY))
        p.addLine(to: CGPoint(x: card.maxX - r, y: card.minY))
        p.addQuadCurve(to: CGPoint(x: card.maxX, y: card.minY + r), control: CGPoint(x: card.maxX, y: card.minY))
        p.addLine(to: CGPoint(x: card.maxX, y: centerY - spikeHalfHeight))
        p.addLine(to: CGPoint(x: rect.maxX, y: centerY))
        p.addLine(to: CGPoint(x: card.maxX, y: centerY + spikeHalfHeight))
        p.addLine(to: CGPoint(x: card.maxX, y: card.maxY - r))
        p.addQuadCurve(to: CGPoint(x: card.maxX - r, y: card.maxY), control: CGPoint(x: card.maxX, y: card.maxY))
        p.addLine(to: CGPoint(x: card.minX + r, y: card.maxY))
        p.addQuadCurve(to: CGPoint(x: card.minX, y: card.maxY - r), control: CGPoint(x: card.minX, y: card.maxY))
        p.addLine(to: CGPoint(x: card.minX, y: card.minY + r))
        p.addQuadCurve(to: CGPoint(x: card.minX + r, y: card.minY), control: CGPoint(x: card.minX, y: card.minY))
        p.closeSubpath()
        return p
    }
}

struct EventDetailView: View {
    @ObservedObject var state: AppState
    var event: CalendarEventItem
    weak var controller: PanelController?
    var panelHeight: CGFloat
    var arrowOffset: CGFloat = 72
    @Binding var measuredHeight: CGFloat

    @State private var joinHovered = false

    static let cardWidth: CGFloat = 340
    static let totalWidth: CGFloat = 352 // card + arrow zone

    var body: some View {
        card
    }

    private var card: some View {
        ZStack(alignment: .topLeading) {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                headerSection
                Divider()
                Text(Self.dateTimeText(for: event))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.primary.opacity(0.85))

                if let url = Self.meetingURL(for: event) {
                    meetingRow(url: url)
                } else if let location = event.location, !location.isEmpty {
                    metaRow(icon: "mappin.and.ellipse", text: location)
                }

                if event.recurrenceText != nil || event.alarmText != nil || event.eventStatus != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        if let recurrenceText = event.recurrenceText {
                            metaRow(icon: "repeat", text: recurrenceText)
                        }
                        if let alarmText = event.alarmText {
                            metaRow(icon: "bell.fill", text: "\(alarmText) · Alert")
                        }
                        if let eventStatus = event.eventStatus {
                            metaRow(icon: "tag.fill", text: eventStatus)
                        }
                    }
                }

                let visibleAttendees = event.attendees.filter { !$0.isOrganizer }
                if !visibleAttendees.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(visibleAttendees) { attendee in
                            attendeeRow(attendee)
                        }
                    }
                }

                Divider()
                HStack(spacing: 7) {
                    Circle()
                        .fill(event.calendarColor.color)
                        .frame(width: 9, height: 9)
                    Text(event.organizerEmail ?? event.organizerName ?? event.calendarTitle)
                        .font(.system(size: 12.5))
                        .lineLimit(1)
                    Spacer()
                    Text(event.calendarTitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if let notes = event.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                    Divider()
                    Text(notes)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack(spacing: 8) {
                    Button {
                        state.openEvent(event)
                    } label: {
                        Label("Open in Calendar", systemImage: "calendar")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.glass)
                    .help("Open this event in Calendar.app")
                    Spacer()
                }
                .padding(.top, 2)
            }
            .padding(16)
            .frame(width: Self.cardWidth, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { geo in
                geo.size.height
            } action: { newHeight in
                if abs(newHeight - measuredHeight) > 1 {
                    measuredHeight = newHeight
                }
            }
        }
        .frame(width: Self.cardWidth, height: panelHeight)
        }
        .frame(width: Self.totalWidth, height: panelHeight, alignment: .topLeading)
        .glassEffect(.regular, in: DetailCardShape(arrowY: arrowOffset))
        .shadow(color: .black.opacity(0.18), radius: 20, x: 0, y: 10)
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(event.title.isEmpty ? String(localized: "Untitled event") : event.title)
                .font(.system(size: 16, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button {
                controller?.hideDetail(animated: true)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.red)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Close details")
        }
    }

    private func meetingRow(url: URL) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "video.fill")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Text(url.host() ?? url.absoluteString)
                .font(.system(size: 12.5))
                .lineLimit(1)
            Spacer()
            // Primary glass Join. Deliberately not a Button: buttons in an
            // inactive panel render dimmed/gray, while a tinted glass
            // capsule view stays vivid (like the selected-day pill).
            Text("Join")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background {
                    Capsule()
                        .glassEffect(.regular.tint(Color.accentColor).interactive(), in: Capsule())
                }
                .contentShape(Capsule())
                .scaleEffect(joinHovered ? 1.06 : 1.0)
                .animation(.spring(response: 0.25, dampingFraction: 0.75), value: joinHovered)
                .onHover { joinHovered = $0 }
                .onTapGesture {
                    NSWorkspace.shared.open(url)
                }
                .pointerStyle(.link)
                .accessibilityLabel("Join meeting")
                .accessibilityAddTraits(.isButton)
                .help(url.absoluteString)
        }
    }

    private func metaRow(icon: String, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 16)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.primary.opacity(0.85))
                .lineLimit(1)
        }
    }

    private func attendeeRow(_ attendee: EventAttendee) -> some View {
        HStack(spacing: 7) {
            Image(systemName: attendeeIcon(attendee.status))
                .font(.system(size: 12))
                .foregroundStyle(attendeeColor(attendee.status))
            Text(attendee.name)
                .font(.system(size: 12.5))
                .lineLimit(1)
            Spacer()
        }
    }

    private func attendeeIcon(_ status: String) -> String {
        switch status {
        case "accepted": return "checkmark.circle.fill"
        case "declined": return "xmark.circle.fill"
        case "tentative": return "questionmark.circle.fill"
        case "pending": return "questionmark.circle.fill"
        default: return "person.circle.fill"
        }
    }

    private func attendeeColor(_ status: String) -> Color {
        switch status {
        case "accepted": return .green
        case "declined": return .red
        case "tentative": return .orange
        default: return .secondary
        }
    }

    // MARK: - Helpers

    static func dateTimeText(for event: CalendarEventItem) -> String {
        let cal = Calendar.current
        let time = DateFormatting.time
        if event.isAllDay {
            let lastDay = cal.adding(days: -1, to: event.endDate)
            if cal.isDate(event.startDate, inSameDayAs: lastDay) {
                return DateFormatting.string("MMM d, yyyy", event.startDate)
            }
            return "\(DateFormatting.string("MMM d", event.startDate)) – \(DateFormatting.string("MMM d, yyyy", lastDay))"
        }
        if cal.isDate(event.startDate, inSameDayAs: event.endDate) {
            return "\(DateFormatting.string("MMM d, yyyy", event.startDate))  \(time.string(from: event.startDate))–\(time.string(from: event.endDate))"
        }
        return "\(DateFormatting.string("MMM d", event.startDate)), \(time.string(from: event.startDate)) – \(DateFormatting.string("MMM d, yyyy", event.endDate)), \(time.string(from: event.endDate))"
    }

    static func meetingURL(for event: CalendarEventItem) -> URL? {
        // 1) Event URL if it looks like a meeting link.
        if let url = event.url, isMeetingURL(url) { return url }
        // 2) First meeting-looking URL in notes/location.
        let texts = [event.notes ?? "", event.location ?? ""].joined(separator: "\n")
        if let regex = try? NSRegularExpression(pattern: "https?://[^\\s\\)]+") {
            let nsText = texts as NSString
            let matches = regex.matches(in: texts, range: NSRange(location: 0, length: nsText.length))
            for match in matches {
                let raw = nsText.substring(with: match.range)
                if let url = URL(string: raw), isMeetingURL(url) { return url }
            }
        }
        // 3) Location that is itself a URL.
        if let location = event.location, let url = URL(string: location), url.host() != nil {
            return url
        }
        // 4) Any event URL.
        return event.url
    }

    private static func isMeetingURL(_ url: URL) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        return host.contains("meet.google") || host.contains("zoom") || host.contains("teams.microsoft")
            || host.contains("webex") || host.hasSuffix(".meet") || host.contains("gotomeeting")
    }

    static func estimatedHeight(for event: CalendarEventItem) -> CGFloat {
        func lines(_ text: String, charsPerLine: Int) -> CGFloat {
            max(1, ceil(Double(max(text.count, 1)) / Double(charsPerLine)))
        }
        var height: CGFloat = 32 // vertical padding
        height += lines(event.title, charsPerLine: 34) * 21 + 10 // header + spacing
        height += 10 + 18 // divider + date
        if meetingURL(for: event) != nil || (event.location?.isEmpty == false) { height += 36 }
        let metaCount = [event.recurrenceText, event.alarmText, event.eventStatus].compactMap { $0 }.count
        height += CGFloat(metaCount) * 24
        let attendeeCount = event.attendees.filter { !$0.isOrganizer }.count
        if attendeeCount > 0 { height += 12 + CGFloat(attendeeCount) * 24 }
        height += 12 + 24 // divider + organizer/calendar row
        if let notes = event.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
            height += 12 + min(lines(notes, charsPerLine: 44) * 17, 220)
        }
        height += 42 // buttons
        return min(max(height, 150), 560)
    }
}

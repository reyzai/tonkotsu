import SwiftUI

/// Frames of agenda rows in the "panelFrame" coordinate space,
/// used to aim the event detail panel's arrow at the clicked row.
struct EventRowFramePreferenceKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

struct EventRow: View {
    var event: CalendarEventItem
    var action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 7) {
                Circle()
                    .fill(event.calendarColor.color)
                    .frame(width: 6, height: 6)
                    .padding(.top, 5)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(event.title.isEmpty ? String(localized: "Untitled event") : event.title)
                            .font(.system(size: 12, weight: event.isOngoingNow ? .semibold : .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if event.isOngoingNow {
                            Text("Now")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .glassEffect(.regular.tint(.red.opacity(0.85)).interactive(), in: Capsule())
                        }
                    }

                    HStack(spacing: 3) {
                        Text(event.timeText)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if let location = event.location, !location.isEmpty {
                            Text("·").foregroundStyle(.tertiary)
                            Image(systemName: "mappin.and.ellipse")
                                .font(.system(size: 8.5))
                                .foregroundStyle(.secondary)
                            Text(location)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(Color.primary.opacity(isHovered ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .background {
            GeometryReader { geo in
                Color.clear.preference(
                    key: EventRowFramePreferenceKey.self,
                    value: [event.id: geo.frame(in: .named("panelFrame"))]
                )
            }
        }
        .onHover { isHovered = $0 }
        .help(event.accessibilityText)
        .accessibilityLabel(event.accessibilityText)
    }
}

struct EmptyAgendaView: View {
    var isDemo: Bool

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.system(size: 16, weight: .light))
                .foregroundStyle(.secondary)
            Text("No upcoming events")
                .font(.system(size: 11.5, weight: .semibold))
            Text(isDemo ? "Pick a day with a dot in the month above." : "Enjoy your free days.")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }
}

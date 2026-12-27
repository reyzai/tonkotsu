import AppKit

/// A link taken from an event. Anyone who can send an invitation controls it,
/// so only web links are opened, and only known meeting services say "Join".
struct EventLink: Equatable {
    let url: URL
    let isMeeting: Bool

    init?(_ url: URL?) {
        guard let url, let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host()?.lowercased(), !host.isEmpty else { return nil }
        self.url = url
        isMeeting = scheme == "https" && Self.meetingDomains.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    var host: String { url.host() ?? "" }

    func open() { NSWorkspace.shared.open(url) }

    /// The best link of an event: a meeting link from its URL, notes or
    /// location, else a location that is itself a link, else the event's URL.
    static func best(url: URL?, notes: String?, location: String?) -> EventLink? {
        let own = EventLink(url)
        if let own, own.isMeeting { return own }
        let text = [notes ?? "", location ?? ""].joined(separator: "\n")
        for match in text.matches(of: /https:\/\/[^\s<>")]+/) {
            if let link = EventLink(URL(string: String(match.output))), link.isMeeting { return link }
        }
        return EventLink(location.flatMap { URL(string: $0) }) ?? own
    }

    private static let meetingDomains = [
        "meet.google.com", "zoom.us", "zoom.com", "zoomgov.com",
        "teams.microsoft.com", "teams.microsoft.us", "teams.live.com",
        "webex.com", "gotomeeting.com", "meet.goto.com",
    ]
}

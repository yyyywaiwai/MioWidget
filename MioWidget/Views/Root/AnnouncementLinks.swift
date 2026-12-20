import SwiftUI

extension View {
    func handleAnnouncementLinks() -> some View {
        modifier(AnnouncementLinks())
    }
}

private struct AnnouncementLinks: ViewModifier {
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content.onOpenURL { url in
            if MioAnnouncement.isOfficialURL(url) { openURL(url) }
        }
    }
}

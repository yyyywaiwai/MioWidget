import SwiftUI

extension View {
    func handleAnnouncementLinks() -> some View {
        modifier(AnnouncementLinks())
    }
}

/// ウィジェットで選んだ記事を、アプリ内ブラウザで開く。
private struct AnnouncementLinks: ViewModifier {
    @Environment(\.openURL) private var openURL
    @State private var browser = InAppBrowser()

    func body(content: Content) -> some View {
        content
            .onOpenURL { url in
                guard MioAnnouncement.isOfficialURL(url) else { return }
                // 起動直後でウィンドウがまだないときは、従来どおり Safari で開く。
                if !browser.open(url) { openURL(url) }
            }
            .inAppBrowserAnchor(browser)
    }
}

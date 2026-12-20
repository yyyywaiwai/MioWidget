import AppIntents
import SwiftUI
import UserNotifications

@main
struct MioWidgetApp: App {
    @UIApplicationDelegateAdaptor(NotificationAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView().handleAnnouncementLinks()
        }
    }
}

final class NotificationAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        removeLegacyMemberCookies()
        UNUserNotificationCenter.current().delegate = self
        MioWidgetShortcuts.updateAppShortcutParameters()
        return true
    }

    /// 旧バージョンがこの App Group に保存した会員サイトの Cookie だけを一度削除する。
    private func removeLegacyMemberCookies() {
        let key = "didRemoveLegacyMemberCookies"
        guard let defaults = AppGroup.userDefaults, !defaults.bool(forKey: key) else { return }
        let storage = HTTPCookieStorage.sharedCookieStorage(forGroupContainerIdentifier: AppGroup.identifier)
        for cookie in storage.cookies ?? [] {
            let domain = cookie.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            if domain == "www.iijmio.jp" || domain == "iijmio.jp" { storage.deleteCookie(cookie) }
        }
        defaults.set(true, forKey: key)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

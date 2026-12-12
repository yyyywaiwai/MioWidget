import Darwin
import Foundation
import UserNotifications

struct UsageAlertDelivery {
    let directory: URL

    func deliver(_ alerts: [UsageAlert], now: Date, send: (UsageAlert) async throws -> Void) async throws {
        guard !alerts.isEmpty else { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // アプリとWidgetのうち先にロックした側だけが配送する。未通知分は次回更新時に再判定。
        let lock = open(directory.appendingPathComponent("usage-alert.lock").path, O_CREAT | O_RDWR, 0o600)
        guard lock >= 0 else { throw POSIXError(.EIO) }
        defer { close(lock) }
        guard flock(lock, LOCK_EX | LOCK_NB) == 0 else {
            if errno == EWOULDBLOCK { return }
            throw POSIXError(.EIO)
        }
        defer { flock(lock, LOCK_UN) }

        let url = directory.appendingPathComponent("usage-alert-delivery.json")
        var delivered: [String: Date]
        do {
            delivered = try JSONDecoder().decode([String: Date].self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile { delivered = [:] }
        delivered = delivered.filter { $0.value > now }
        for alert in alerts where alert.expiresAt > now && delivered[alert.identifier] == nil {
            try Task.checkCancellation()
            try await send(alert)
            delivered[alert.identifier] = alert.expiresAt
            try JSONEncoder().encode(delivered).write(to: url, options: .atomic)
        }
    }
}

#if os(iOS)
@MainActor
enum UsageAlertNotifier {
    static func notify(payload: AggregatePayload, freshDailyUsage: [DailyUsageService], accountID: String) async {
        let settings = AppGroup.usageAlerts.load() ?? .default
        let alerts = UsageAlert.candidates(payload: payload, freshDailyUsage: freshDailyUsage,
                                           settings: settings, accountID: accountID, now: Date())
        guard !alerts.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }
        do {
            guard let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.identifier)
            else { throw CocoaError(.fileNoSuchFile) }
            try await UsageAlertDelivery(directory: directory).deliver(alerts, now: Date()) { alert in
                // 許可の照会中に設定やアカウントが変わっていれば送らない。
                guard (AppGroup.usageAlerts.load() ?? .default) == settings,
                      try AppGroup.session.load()?.mioId == accountID else { throw CancellationError() }
                let content = UNMutableNotificationContent()
                content.title = "使いすぎアラート"
                content.body = alert.body
                content.sound = .default
                try await center.add(.init(identifier: alert.identifier, content: content, trigger: nil))
            }
        } catch {
            guard !(error is CancellationError) else { return }
            RefreshLogStore().append(.usageAlert, error: "データ更新は成功しましたが、通知の登録に失敗しました: \(error.localizedDescription)")
        }
    }
}
#endif

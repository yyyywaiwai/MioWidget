import AppIntents
import WidgetKit

struct SetWidgetHighSpeedIntent: AppIntent {
    static var title: LocalizedStringResource { "高速通信を切り替える" }
    static var isDiscoverable: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }

    @Parameter(title: "対象回線") var lineID: String
    @Parameter(title: "高速通信") var enabled: Bool

    init() {}

    init(lineID: String, enabled: Bool) {
        self.lineID = lineID
        self.enabled = enabled
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // タップ時の値を反転するのではなく、表示した回線・変更先をそのまま使う。
        // 古いスイッチの連打や別のウィジェットからの変更で、元の状態に戻さない。
        guard AppGroup.snapshot.load()?.highSpeedState(for: lineID, at: Date()) == .current(!enabled) else {
            return .result(dialog: "回線の最新の状態を確認してください")
        }
        guard let update = WidgetUpdate() else { return .result(dialog: "更新中です") }
        var failedSwitch: (lineID: String, error: Error)?
        defer { update.finish(failedSwitch: failedSwitch) }

        await WidgetRefreshCoordinator.shared.waitForAutomaticRefresh()
        guard let latest = update.activeSnapshot,
              latest.highSpeedService(id: lineID)?.highSpeedEnabled == !enabled else {
            return .result(dialog: "回線の情報が変わりました。最新の状態を確認してください")
        }
        do {
            try Task.checkCancellation()
            _ = try await WidgetRefreshService().setHighSpeed(enabled: enabled, lineID: lineID, update: update)
            RefreshLogStore().append(.widgetHighSpeed)
            return .result(dialog: enabled ? "高速通信をオンにしました" : "高速通信をオフにしました")
        } catch {
            failedSwitch = (lineID, error)
            RefreshLogStore().append(.widgetHighSpeed, error: error.localizedDescription)
            await WidgetRefreshCoordinator.shared.postponeAutomaticRetry()
            return .result(dialog: "\(HighSpeedError.alertTitle)\n\(HighSpeedError.message(for: error))")
        }
    }
}

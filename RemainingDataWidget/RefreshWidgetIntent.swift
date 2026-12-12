import AppIntents
import WidgetKit

struct RefreshWidgetIntent: AppIntent {
    static var title: LocalizedStringResource { "データ更新" }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let startedAt = Date()
        let current = AppGroup.snapshot.load() ?? WidgetSnapshot(fetchedAt: startedAt, services: [])
        guard !current.isRefreshing(at: startedAt) else {
            return .result(dialog: "更新中です")
        }
        AppGroup.snapshot.save(current.updatingRefreshStart(startedAt).updatingSuccessUntil(nil))
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.remainingData)
        defer {
            // ログアウトや、期限切れ後に開始された別の更新を上書きしない。
            if let latest = AppGroup.snapshot.load(), latest.refreshStartedAt == startedAt {
                AppGroup.snapshot.save(latest.updatingRefreshStart(nil))
            }
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.remainingData)
        }
        do {
            try await WidgetRefreshService().refreshAndLog(.widgetManual)
            return .result(dialog: "最新の情報を取得しました")
        } catch {
            await WidgetRefreshCoordinator.shared.postponeAutomaticRetry()
            if case WidgetRefreshError.missingCredentials = error {
                return .result(dialog: "アプリで資格情報を入力してください")
            }
            return .result(dialog: "更新に失敗しました: \(error.localizedDescription)")
        }
    }
}

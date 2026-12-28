import AppIntents
import WidgetKit

struct RefreshWidgetIntent: AppIntent {
    static var title: LocalizedStringResource { "データ更新" }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let update = WidgetUpdate() else { return .result(dialog: "更新中です") }
        defer { update.finish() }
        do {
            try await WidgetRefreshService().refreshAndLog(.widgetManual, update: update)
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

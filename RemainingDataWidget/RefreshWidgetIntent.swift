import AppIntents
import WidgetKit

struct RefreshWidgetIntent: AppIntent {
    static var title: LocalizedStringResource { "データ更新" }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        func setRefreshing(_ value: Bool) {
            let current = AppGroup.snapshot.load() ?? WidgetSnapshot(fetchedAt: Date(), primaryService: nil)
            let updated = current.updatingRefreshingState(value)
            AppGroup.snapshot.save(value ? updated.updatingSuccessUntil(nil) : updated)
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.remainingData)
        }

        setRefreshing(true)
        defer { setRefreshing(false) }
        do {
            try await WidgetRefreshService().refreshAndLog(.widgetManual)
            return .result(dialog: "最新の情報を取得しました")
        } catch WidgetRefreshError.missingCredentials {
            return .result(dialog: "アプリで資格情報を入力してください")
        } catch {
            return .result(dialog: "更新に失敗しました: \(error.localizedDescription)")
        }
    }
}

import Foundation
import WidgetKit

/// アプリと拡張で更新中の表示と操作の開始時刻を共有する。中断時の期限はタイムラインと共通。
struct WidgetUpdate {
    private let startedAt = Date()

    @MainActor init?() {
        let current = AppGroup.snapshot.load() ?? WidgetSnapshot(fetchedAt: startedAt, services: [])
        guard !current.isRefreshing(at: startedAt) else { return nil }
        AppGroup.snapshot.save(current.updatingRefreshStart(startedAt).updatingSuccessUntil(nil))
        WidgetCenter.shared.reloadAllTimelines()
    }

    var activeSnapshot: WidgetSnapshot? {
        guard let latest = AppGroup.snapshot.load(), latest.ownsRefresh(startedAt: startedAt, at: Date()) else { return nil }
        return latest
    }

    @MainActor func finish(failedSwitch: (lineID: String, error: Error)? = nil) {
        // ログアウトや、期限切れ後に開始された別の更新を上書きしない。
        if var latest = AppGroup.snapshot.load(), latest.refreshStartedAt == startedAt {
            if let failedSwitch {
                latest.recordHighSpeedFailure(for: failedSwitch.lineID, error: failedSwitch.error, at: Date())
            }
            AppGroup.snapshot.save(latest.updatingRefreshStart(nil))
        }
        Self.reloadAll()
    }

    @MainActor static func reloadControls() {
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadControls(ofKind: WidgetKind.highSpeedControl)
        }
    }

    @MainActor static func reloadAll() {
        WidgetCenter.shared.reloadAllTimelines()
        reloadControls()
    }
}

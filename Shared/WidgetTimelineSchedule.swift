import Foundation

/// 更新完了の表示期限と次回の取得時刻は別に扱う。
struct WidgetTimelineSchedule {
    typealias Entry = (date: Date, snapshot: WidgetSnapshot?)
    static let refreshInterval: TimeInterval = 30 * 60
    private(set) var entries: [Entry]
    let refreshDate: Date

    init(snapshot: WidgetSnapshot?, now: Date) {
        entries = [(snapshot?.fetchedAt ?? now, snapshot)]
        if let snapshot, let expiry = snapshot.successUntil, expiry > now {
            entries.append((expiry, snapshot.updatingSuccessUntil(nil)))
        }
        refreshDate = now.addingTimeInterval(Self.refreshInterval)
    }
}

import Foundation

/// 更新完了の表示期限と次回の取得時刻は別に扱う。
struct WidgetTimelineSchedule {
    typealias Entry = (date: Date, snapshot: WidgetSnapshot?)
    static let refreshInterval: TimeInterval = 30 * 60
    private(set) var entries: [Entry]
    let refreshDate: Date

    init(snapshot: WidgetSnapshot?, now: Date) {
        entries = [(now, snapshot)]
        refreshDate = now.addingTimeInterval(Self.refreshInterval)
        guard let snapshot else { return }
        var transitions = Set<Date>()
        if let expiry = snapshot.successUntil, expiry > now { transitions.insert(expiry) }
        if snapshot.isRefreshing(at: now), let deadline = snapshot.refreshDeadline {
            transitions.insert(deadline)
        }
        // 再試行できる時刻に表示だけを戻す。切り替え要求は自動送信しない。
        for deadline in snapshot.services.compactMap(\.highSpeedRetryAfter) where deadline > now {
            transitions.insert(deadline)
        }
        // 次の通信が遅れても、日本時間の午前0時で「今日」と日別グラフを切り替える。
        if !snapshot.services.isEmpty, let midnight = UsageDateLabel.calendar.dateInterval(of: .day, for: now)?.end {
            transitions.insert(midnight)
        }
        for date in transitions.sorted() {
            var next = snapshot
            if !snapshot.showsSuccess(at: date) { next = next.updatingSuccessUntil(nil) }
            if !snapshot.isRefreshing(at: date) { next = next.updatingRefreshStart(nil) }
            entries.append((date, next))
        }
    }
}

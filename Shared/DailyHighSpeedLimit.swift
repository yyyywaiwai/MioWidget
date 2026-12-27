import Foundation

/// 自動オフに成功した回線だけ、翌日以降にオンに戻す。手動操作後も当日中は再度オフにしない。
struct DailyHighSpeedLimit: Codable, Equatable {
    static let store = DefaultsStore<Self>("highSpeed.dailyLimit.v1", sharedOnly: true)

    private struct Stop: Codable, Equatable {
        let owner: String
        let resetAt: Date
        var shouldRestore = true
    }

    private var stops: [String: Stop] = [:]

    struct Change {
        let accountID, lineID, serviceCode, dayLabel: String
        let lineNumber, limitMB: Int
        let resetAt: Date
        let enabled: Bool

        fileprivate var owner: String { UsageAlert.digest([accountID, serviceCode]) }

        var alert: UsageAlert? {
            guard !enabled else { return nil }
            let dailyID = UsageAlert.identifier(accountID: accountID, lineID: lineID, period: "今日", label: dayLabel)
            return UsageAlert(identifier: "high-speed-limit.\(dailyID)",
                              body: "回線\(lineNumber)の高速通信量が1日の上限（\(limitMB) MB）に達したため、高速通信をオフにしました。",
                              expiresAt: resetAt, title: "高速通信の自動オフ", replacesIdentifier: dailyID)
        }
    }

    mutating func changes(top: TrafficSummary, freshDailyUsage: [DailyUsageService], limitMB: Int?,
                          accountID: String, now: Date) -> [Change] {
        guard let limitMB, limitMB > 0, !accountID.isEmpty,
              let today = WidgetSample.labels(endingAt: now, daily: true).last,
              let resetAt = UsageDateLabel.calendar.dateInterval(of: .day, for: now)?.end else { return [] }
        var changes: [Change] = []
        for (index, line) in top.serviceInfoList.enumerated() {
            guard top.switchableLine(id: line.id) != nil, let code = line.serviceCode,
                  let enabled = line.highSpeedEnabled else { continue }
            let stop = stops[line.id]
            let sameOwner = stop?.owner == UsageAlert.digest([accountID, code])
            if enabled && sameOwner { cancelRestore(lineID: line.id) }
            let services = freshDailyUsage.filter { $0.lineID == line.id }
            guard services.count == 1, let entries = services.first?.entries.filter({ $0.id == today }),
                  entries.count == 1, let entry = entries.first, entry.hasData,
                  let used = entry.highSpeedMB, used.isFinite, used >= 0 else { continue }

            if enabled {
                guard used >= Double(limitMB), !sameOwner || stop?.resetAt != resetAt else { continue }
            } else {
                guard used < Double(limitMB), sameOwner, let stop, stop.shouldRestore, now >= stop.resetAt else { continue }
            }
            changes.append(Change(accountID: accountID, lineID: line.id, serviceCode: code, dayLabel: today,
                                  lineNumber: index + 1, limitMB: limitMB, resetAt: resetAt, enabled: !enabled))
        }
        return changes
    }

    mutating func cancelRestore(lineID: String) {
        stops[lineID]?.shouldRestore = false
    }

    mutating func recordSuccess(_ change: Change) {
        stops[change.lineID] = change.enabled ? nil : Stop(owner: change.owner, resetAt: change.resetAt)
    }
}

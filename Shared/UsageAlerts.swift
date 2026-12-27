import CryptoKit
import Foundation

struct UsageAlertSettings: Codable, Equatable {
    var isEnabled = false
    var monthlyThresholdMB, dailyThresholdMB: Int?
    var isHighSpeedAutoOffEnabled = false

    static let `default` = UsageAlertSettings()
    var dailyHighSpeedLimitMB: Int? {
        guard isEnabled, isHighSpeedAutoOffEnabled, let dailyThresholdMB, dailyThresholdMB > 0 else { return nil }
        return dailyThresholdMB
    }

    // /dataTraffic に当日の高速通信量が含まれない回線では /pastDataTraffic が必要。
    var needsFreshHistory: Bool {
        (isEnabled && (monthlyThresholdMB ?? 0) > 0) || dailyHighSpeedLimitMB != nil
    }
}

extension UsageAlertSettings {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try values.decode(Bool.self, forKey: .isEnabled)
        monthlyThresholdMB = try values.decodeIfPresent(Int.self, forKey: .monthlyThresholdMB)
        dailyThresholdMB = try values.decodeIfPresent(Int.self, forKey: .dailyThresholdMB)
        isHighSpeedAutoOffEnabled = try values.decodeIfPresent(Bool.self, forKey: .isHighSpeedAutoOffEnabled) ?? false
    }
}

struct UsageAlert: Equatable {
    let identifier, body: String
    let expiresAt: Date
    var title = "使いすぎアラート"
    var replacesIdentifier: String?

    static func digest(_ components: [String]) -> String {
        let key = components.map { "\($0.utf8.count):\($0)" }.joined()
        return SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func identifier(accountID: String, lineID: String, period: String, label: String) -> String {
        "usage-alert.\(digest([accountID, lineID, period, label]))"
    }

    static func candidates(payload: AggregatePayload, freshDailyUsage: [DailyUsageService],
                           settings: UsageAlertSettings, accountID: String, now: Date) -> [UsageAlert] {
        guard settings.isEnabled, !accountID.isEmpty else { return [] }
        let calendar = UsageDateLabel.calendar
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        guard let year = parts.year, let month = parts.month, let day = parts.day,
              let monthEnd = calendar.dateInterval(of: .month, for: now)?.end,
              let dayEnd = calendar.dateInterval(of: .day, for: now)?.end else { return [] }
        let monthLabel = String(format: "%04d年%02d月", year, month)
        let dayLabel = monthLabel + String(format: "%02d日", day)
        var alerts: [UsageAlert] = []
        for (index, line) in payload.top.serviceInfoList.enumerated() {
            let suffix = line.phoneNo?.filter(\.isNumber).suffix(4) ?? ""
            let name = suffix.isEmpty ? "回線\(index + 1)" : "回線（末尾\(suffix)）"

            func append<Entry>(_ period: String, from services: [UsageService<Entry>], label: String,
                               until: Date, threshold: Int?, unit: Double) {
                guard let threshold, threshold > 0,
                      let service = services.first(where: { $0.lineID == line.id }),
                      let entry = service.entries.first(where: { $0.id == label && $0.hasData }) else { return }
                let totalMB = entry.total * unit
                guard totalMB.isFinite, totalMB > Double(threshold),
                      (entry.highSpeed ?? 0) >= 0, (entry.lowSpeed ?? 0) >= 0 else { return }
                let id = identifier(accountID: accountID, lineID: line.id, period: period, label: label)
                alerts.append(UsageAlert(identifier: id,
                    body: "\(name)の\(period)の使用量が\(threshold) MBを超えました。", expiresAt: until))
            }

            // 残量のみ更新した場合、保持した月次値では通知しない。
            if payload.historyFetchedAt == payload.fetchedAt {
                append("今月", from: payload.monthlyUsage, label: monthLabel, until: monthEnd,
                       threshold: settings.monthlyThresholdMB, unit: 1024)
            }
            append("今日", from: freshDailyUsage, label: dayLabel, until: dayEnd,
                   threshold: settings.dailyThresholdMB, unit: 1)
        }
        return alerts
    }
}

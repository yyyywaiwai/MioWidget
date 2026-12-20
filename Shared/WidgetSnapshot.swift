import Foundation

enum WidgetKind {
    static let remainingData = "RemainingDataWidget"
    static let highSpeed = "MioHighSpeedWidget"
    static let highSpeedControl = "MioHighSpeedControl"
    static let announcements = "MioAnnouncementsWidget"
}

enum WidgetHighSpeedState: Equatable {
    case unavailable, refreshing, failed, unknown
    case rateLimited(until: Date)
    case current(Bool)
}

/// 日別は MB、月別は GB、請求は円。欠測と実測の 0 は区別する。
struct WidgetSample: Identifiable, Codable, Equatable {
    let id: String
    let value: Double?

    var axisLabel: String {
        let digits = id.suffix(3).prefix(2)
        return "\(Int(digits) ?? 0)" + (id.hasSuffix("月") ? "月" : "")
    }

    static func labels(endingAt date: Date, daily: Bool) -> [String] {
        let calendar = UsageDateLabel.calendar
        return (0..<(daily ? 7 : 5)).reversed().compactMap { offset in
            guard let time = calendar.date(byAdding: daily ? .day : .month, value: -offset, to: date) else { return nil }
            let month = String(format: "%04d年%02d月", calendar.component(.year, from: time),
                               calendar.component(.month, from: time))
            return daily ? month + String(format: "%02d日", calendar.component(.day, from: time)) : month
        }
    }
}

struct WidgetServiceSnapshot: Identifiable, Codable, Equatable {
    let id: String
    let number: Int
    let serviceName: String
    let phoneSuffix: String?
    let totalCapacityGB, remainingGB: Double?
    var highSpeedEnabled: Bool?
    var highSpeedRetryAfter: Date?
    var remainingFetchedAt: Date?
    var todayFetchedAt: Date?
    var dailyFetchedAt: Date?
    var dailyMB: [String: Double] = [:]
    var monthlyGB: [String: Double] = [:]

    var usedGB: Double? {
        guard let totalCapacityGB, totalCapacityGB > 0, let remainingGB, remainingGB >= 0 else { return nil }
        return max(totalCapacityGB - remainingGB, 0)
    }
    var remainingRatio: Double? { ratio(of: remainingGB) }
    var usedRatio: Double? { ratio(of: usedGB) }

    private func ratio(of value: Double?) -> Double? {
        guard let totalCapacityGB, totalCapacityGB > 0, let value, value >= 0 else { return nil }
        return min(value / totalCapacityGB, 1)
    }

    // 表示日を基準に組み立てる。日付が変わった後は前日の使用量を「今日」として表示しない。
    func samples(endingAt date: Date, daily: Bool) -> [WidgetSample] {
        let usage = daily ? dailyMB : monthlyGB
        return WidgetSample.labels(endingAt: date, daily: daily).map { WidgetSample(id: $0, value: usage[$0]) }
    }
}

struct WidgetSnapshot: Codable, Equatable {
    let fetchedAt: Date
    private(set) var services: [WidgetServiceSnapshot]
    var bills: [WidgetSample] = []
    var historyFetchedAt: Date?
    private(set) var refreshStartedAt: Date?
    private(set) var successUntil: Date?
    var failedHighSpeedLineIDs: Set<String>?
    var highSpeedChangedAt: Date?

    func selectedServices(ids: [String], limit: Int) -> [WidgetServiceSnapshot] {
        var seen = Set<String>()
        let selected = ids.compactMap { id -> WidgetServiceSnapshot? in
            guard seen.insert(id).inserted else { return nil }
            return services.first { $0.id == id }
        }
        return Array((selected.isEmpty ? services : selected).prefix(max(0, limit)))
    }

    // 表示用の選択と違い、指定した回線が消えていても別の回線には切り替えない。
    func highSpeedService(id: String?) -> WidgetServiceSnapshot? {
        guard let id = id ?? services.first?.id, !id.isEmpty else { return nil }
        let matches = services.filter { $0.id == id }
        return matches.count == 1 ? matches.first : nil
    }

    func highSpeedState(for lineID: String, at date: Date) -> WidgetHighSpeedState {
        guard let line = highSpeedService(id: lineID) else { return .unavailable }
        if isRefreshing(at: date) { return .refreshing }
        if let deadline = line.highSpeedRetryAfter, date < deadline {
            return .rateLimited(until: deadline)
        }
        if failedHighSpeedLineIDs?.contains(lineID) == true { return .failed }
        guard let enabled = line.highSpeedEnabled else { return .unknown }
        return .current(enabled)
    }

    static let highSpeedRetryInterval: TimeInterval = 60

    mutating func recordHighSpeedFailure(for lineID: String, error: Error, at date: Date) {
        guard highSpeedService(id: lineID) != nil,
              let index = services.firstIndex(where: { $0.id == lineID }) else { return }
        if case HighSpeedError.tooFrequent = error {
            // 切替が明示的に拒否された場合だけ、待ち時間の後に元のスイッチに戻す。
            services[index].highSpeedRetryAfter = date.addingTimeInterval(Self.highSpeedRetryInterval)
        } else {
            // 通信断などで変更結果が不明なときは、再取得するまで切り替えない。
            failedHighSpeedLineIDs = (failedHighSpeedLineIDs ?? []).union([lineID])
        }
    }

    // 末尾4桁が同じ複数回線を、狭い表示でも取り違えないようにする。
    func shortLineName(for service: WidgetServiceSnapshot) -> String {
        if let suffix = service.phoneSuffix, !services.contains(where: { $0.id != service.id && $0.phoneSuffix == suffix }) {
            return suffix
        }
        return "回線\(service.number)"
    }

    func showsSuccess(at date: Date) -> Bool { successUntil.map { $0 > date } ?? false }

    // Intent が中断されても、再度手動更新できるようにする。開始時刻は更新の識別にも使う。
    static let refreshTimeout: TimeInterval = 120
    var refreshDeadline: Date? { refreshStartedAt?.addingTimeInterval(Self.refreshTimeout) }

    func isRefreshing(at date: Date) -> Bool {
        guard let refreshStartedAt else { return false }
        return (0..<Self.refreshTimeout).contains(date.timeIntervalSince(refreshStartedAt))
    }

    func ownsRefresh(startedAt: Date, at date: Date) -> Bool {
        refreshStartedAt == startedAt && isRefreshing(at: date)
    }

    func canSkipAutomaticRefresh(at date: Date) -> Bool {
        if isRefreshing(at: date) { return true }
        // 切替直後の全ウィジェットの再描画で、変更前のサーバーキャッシュを取得しない。
        return !services.isEmpty && [fetchedAt, highSpeedChangedAt].compactMap { $0 }.contains {
            (0..<60).contains(date.timeIntervalSince($0))
        }
    }

    func canSkipControlRefresh(at date: Date) -> Bool {
        if isRefreshing(at: date) { return true }
        return !services.isEmpty && [fetchedAt, highSpeedChangedAt].compactMap { $0 }.contains {
            (0..<WidgetTimelineSchedule.refreshInterval).contains(date.timeIntervalSince($0))
        }
    }

    func updatingRefreshStart(_ date: Date?) -> Self {
        var copy = self
        copy.refreshStartedAt = date
        return copy
    }

    func updatingSuccessUntil(_ date: Date?) -> Self {
        var copy = self
        copy.successUntil = date
        return copy
    }
}

extension WidgetSnapshot {
    // 旧 v2 は先頭回線だけを保存していた。回線 ID が判明するまで選択候補・補完には使わない。
    private enum LegacyKeys: CodingKey { case primaryService }
    private struct LegacyService: Decodable {
        let serviceName: String
        let totalCapacityGB, remainingGB: Double
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        fetchedAt = try values.decode(Date.self, forKey: .fetchedAt)
        if let lines = try values.decodeIfPresent([WidgetServiceSnapshot].self, forKey: .services) {
            services = lines
        } else if let old = try decoder.container(keyedBy: LegacyKeys.self)
            .decodeIfPresent(LegacyService.self, forKey: .primaryService) {
            // 旧形式の欠測時は残量を 0、容量を max(残量, 0.01) としていた。曖昧な値は再取得まで隠す。
            let hasCapacity = old.totalCapacityGB > 0 && old.totalCapacityGB != max(old.remainingGB, 0.01)
            services = [.init(id: "", number: 1, serviceName: old.serviceName, phoneSuffix: nil,
                              totalCapacityGB: hasCapacity ? old.totalCapacityGB : nil,
                              remainingGB: old.remainingGB > 0 ? old.remainingGB : nil)]
        } else {
            services = []
        }
        bills = try values.decodeIfPresent([WidgetSample].self, forKey: .bills) ?? []
        historyFetchedAt = try values.decodeIfPresent(Date.self, forKey: .historyFetchedAt)
        // 旧 isRefreshing は開始時刻がないので引き継がない。
        refreshStartedAt = try values.decodeIfPresent(Date.self, forKey: .refreshStartedAt)
        successUntil = try values.decodeIfPresent(Date.self, forKey: .successUntil)
        failedHighSpeedLineIDs = try values.decodeIfPresent(Set<String>.self, forKey: .failedHighSpeedLineIDs)
        highSpeedChangedAt = try values.decodeIfPresent(Date.self, forKey: .highSpeedChangedAt)
    }
}

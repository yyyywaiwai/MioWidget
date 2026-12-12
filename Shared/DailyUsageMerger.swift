import Foundation

enum DailyUsageMerger {
    /// HTMLのhdoCodeをGAPI回線IDへ変換する。契約ID共有の回線を取り違えない。
    static func match(history: [DailyUsageService], lines: [TrafficSummary.ServiceInfo]) throws -> [DailyUsageService] {
        var seen = Set<String>()
        return try history.map { service in
            let direct = lines.filter { $0.id == service.lineID }
            let title = service.titlePrimary.filter(\.isNumber)
            let detail = service.titleDetail?.replacingOccurrences(of: "-", with: "") ?? ""
            let candidates = direct.isEmpty ? lines.filter { line in
                guard let phone = line.phoneNo?.filter(\.isNumber), !phone.isEmpty else { return false }
                return title == phone || detail.contains(phone)
            } : direct
            guard candidates.count == 1, let line = candidates.first,
                  seen.insert(line.id).inserted else { throw WidgetRefreshError.unmatchedThirtyDayLine }
            return .init(lineID: line.id, titlePrimary: line.displayPlanName, titleDetail: line.phoneNo, entries: service.entries)
        }
    }

    /// GAPIの実測値を優先し、過去30日・低速データだけを補完する。
    static func merge(history: [DailyUsageService], current: [DailyUsageService]) -> [DailyUsageService] {
        let byID = Dictionary(history.lazy.map { ($0.id, $0.entries) }, uniquingKeysWith: { _, last in last })
        return current.map { service in
            var days = Dictionary((byID[service.id] ?? []).lazy.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
            // 日付ラベルの再解析を避け、既に正規化された GAPI 行の欠損値だけを埋める。
            for var day in service.entries where day.hasData {
                day.highSpeedMB = day.highSpeedMB ?? days[day.id]?.highSpeedMB
                day.lowSpeedMB = day.lowSpeedMB ?? days[day.id]?.lowSpeedMB
                days[day.id] = day
            }
            return .init(lineID: service.id, titlePrimary: service.titlePrimary, titleDetail: service.titleDetail,
                         entries: days.values.sorted { $0.id > $1.id })
        }
    }
}

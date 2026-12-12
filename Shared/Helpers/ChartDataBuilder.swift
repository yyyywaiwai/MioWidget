import Foundation

extension UsageChartDefault {
    func exceedsThreshold(_ entry: some UsageEntry, settings: UsageAlertSettings) -> Bool {
        let threshold = self == .monthly ? settings.monthlyThresholdMB : settings.dailyThresholdMB
        guard settings.isEnabled, let threshold, threshold > 0, entry.hasData,
              (entry.highSpeed ?? 0) >= 0, (entry.lowSpeed ?? 0) >= 0 else { return false }
        let megabytes = self == .monthly ? entry.total * 1024 : entry.total
        return megabytes.isFinite && megabytes > Double(threshold)
    }

    // 棒の高さは全回線の合計。警告だけは一覧・通知と同様、回線ごとに判定する。
    func warningIDs<Entry>(in services: [UsageService<Entry>], settings: UsageAlertSettings) -> Set<String> {
        guard settings.isEnabled else { return [] }
        return Set(services.lazy.flatMap(\.entries).filter { exceedsThreshold($0, settings: settings) }.map(\.id))
    }
}

struct UsageChartPoint: Identifiable, Equatable {
    let rawKey: String
    let displayLabel: String
    let value: Double
    let date: Date?
    var id: String { rawKey }
    var sortKey: Int { chartSortKey(date, fallback: rawKey) }
}

/// 表示範囲と選択を保持する。再表示時のアニメーションは SwiftUI 側で制御する。
struct UsageChartState {
    private(set) var points: [UsageChartPoint] = []
    private(set) var displayCount = 7
    private(set) var animationToken = ""
    var selectedIndex: Int?

    var indexedPoints: some RandomAccessCollection<(index: Int, id: String, value: Double)> {
        points.indices.lazy.map { ($0, points[$0].id, points[$0].value) }
    }

    var selectedPoint: UsageChartPoint? {
        guard let selectedIndex, points.indices.contains(selectedIndex) else { return nil }
        return points[selectedIndex]
    }

    var selectedX: Double? {
        get { selectedIndex.map(Double.init) }
        set {
            if let newValue { selectedIndex = index(for: newValue) ?? selectedIndex }
            else { selectedIndex = nil }
        }
    }

    var yMaxValue: Double { max(1, (points.map(\.value).max() ?? 1) * 1.08) }
    var axisPositions: [Double] { points.indices.map(Double.init) }
    var barWidth: Double { max(4, min(20, 260 / Double(max(1, points.count)))) }

    mutating func rebuild(points allPoints: [UsageChartPoint], displayCount: Int) {
        let visible = allPoints.suffix(max(0, displayCount))
        let token = visible.map { "\($0.id)-\($0.value)" }.joined(separator: "|")
        guard self.displayCount != displayCount || animationToken != token else { return }
        points = Array(visible)
        self.displayCount = displayCount
        selectedIndex = points.indices.last
        animationToken = token
    }

    func index(for value: Double) -> Int? {
        guard let last = points.indices.last, value.isFinite else { return nil }
        return Int(min(max(value, 0), Double(last)).rounded())
    }
}

func monthlyChartPoints(from services: [MonthlyUsageService]) -> [UsageChartPoint] {
    Array(usageChartPoints(services, daily: false).suffix(14))
}

func dailyChartPoints(from services: [DailyUsageService]) -> [UsageChartPoint] {
    usageChartPoints(services, daily: true)
}

private func usageChartPoints<Entry>(_ services: [UsageService<Entry>], daily: Bool) -> [UsageChartPoint] {
    var totals: [String: Double] = [:]
    for entry in services.lazy.flatMap(\.entries) {
        totals[entry.id, default: 0] += entry.total
    }
    return totals.map { key, total in
        let date = chartDate(key, daily: daily)
        let label = date.map { axisLabel($0, daily: daily) } ?? key
        return UsageChartPoint(rawKey: key, displayLabel: label, value: total, date: date)
    }.sorted { $0.sortKey < $1.sortKey }
}

struct BillChartPoint: Identifiable {
    let entry: BillSummaryResponse.BillEntry
    let date: Date?
    var id: String { entry.id }
    var value: Double { Double(entry.totalAmount ?? 0) }
    var isUnpaid: Bool { entry.isUnpaid == true }
    var sortKey: Int { chartSortKey(date, fallback: entry.month ?? "") }
}

func billingChartPoints(from bill: BillSummaryResponse) -> [BillChartPoint] {
    Array(bill.billList.map(\.chartPoint).sorted { $0.sortKey < $1.sortKey }.suffix(14))
}

func billingAxisLabel(for point: BillChartPoint) -> String {
    point.date.map { axisLabel($0, daily: false) } ?? point.entry.formattedMonth
}

func discreteDomain(forCount count: Int) -> ClosedRange<Double> {
    -0.5...(Double(max(1, count)) - 0.5)
}

private func axisLabel(_ date: Date, daily: Bool) -> String {
    let month = Calendar.current.component(.month, from: date)
    return daily ? "\(month)/\(Calendar.current.component(.day, from: date))" : "\(month)月"
}

private func chartSortKey(_ date: Date?, fallback: String) -> Int {
    date.map { Int($0.timeIntervalSinceReferenceDate) } ?? Int(fallback.filter(\.isNumber)) ?? 0
}

/// 年先頭・年末尾・年省略・区切りなしの各形式を、月別と日別で同じ順序で解釈する。
private func chartDate(_ label: String, daily: Bool = false) -> Date? {
    let calendar = Calendar.current
    let parts = label.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    let year: Int, month: Int, day: Int?
    if parts.count >= 2, parts[0] >= 1000 {
        (year, month, day) = (parts[0], parts[1], parts.dropFirst(2).first)
    } else if parts.count >= 2, let last = parts.last, last >= 1000 {
        (year, month, day) = (last, parts[0], parts.count > 2 ? parts[1] : nil)
    } else if let first = parts.first, first < 1000 {
        (year, month, day) = (calendar.component(.year, from: Date()), first, parts.count == 2 ? parts[1] : nil)
    } else {
        let digits = label.filter(\.isNumber)
        guard let y = Int(digits.prefix(4)), let m = Int(digits.dropFirst(4).prefix(2)) else { return nil }
        (year, month, day) = (y, m, Int(digits.dropFirst(6).prefix(2)))
    }
    let components = DateComponents(year: year, month: month, day: daily ? day ?? 1 : 1)
    return calendar.date(from: components) ?? calendar.date(from: DateComponents(year: year, month: month, day: 1))
}

extension BillSummaryResponse {
    var latestEntry: BillEntry? { billList.lazy.map(\.chartPoint).max { $0.sortKey < $1.sortKey }?.entry }
}

extension BillSummaryResponse.BillEntry {
    fileprivate var chartPoint: BillChartPoint { .init(entry: self, date: chartDate(month ?? "")) }
    var plainAmountText: String { totalAmount.map { "\($0.formatted())円" } ?? "-" }
}

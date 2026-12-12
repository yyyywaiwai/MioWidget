import SwiftUI
import WidgetKit

extension WidgetContent {
    var title: String {
        switch self {
        case .balance: "データ残量"
        case .daily: "日別使用量"
        case .monthly: "月別使用量"
        case .billing: "請求額"
        }
    }

    var compactTitle: String {
        switch self {
        case .balance: "残量"
        case .daily: "日別"
        case .monthly: "月別"
        case .billing: title
        }
    }

    var icon: String {
        switch self {
        case .balance: "simcard.fill"
        case .daily: "chart.bar.fill"
        case .monthly: "calendar"
        case .billing: "yensign.circle.fill"
        }
    }
}

/// 1回線分、または契約全体の請求額。最新の値とグラフは同じ系列から表示する。
struct WidgetSeries: Identifiable {
    let service: WidgetServiceSnapshot?
    let samples: [WidgetSample]
    var id: String { service?.id ?? "billing" }
}

@MainActor
struct RemainingDataPresentation {
    let entry: RemainingDataEntry
    let family: WidgetFamily
    let series: [WidgetSeries]
    let chartMaximum: Double

    init(entry: RemainingDataEntry, family: WidgetFamily) {
        self.entry = entry
        self.family = family
        if entry.content == .billing {
            let bills = entry.snapshot?.bills ?? []
            series = bills.isEmpty ? [] : [.init(service: nil, samples: bills)]
        } else {
            let limit = family == .systemLarge ? 4 : family == .systemMedium ? 2 : 1
            let lines = entry.snapshot?.selectedServices(ids: entry.lineIDs, limit: limit) ?? []
            series = lines.map {
                WidgetSeries(service: $0, samples: $0.samples(endingAt: entry.date, daily: entry.content != .monthly))
            }
        }
        // 同じウィジェット内の棒グラフは、回線間で高さを比較できるようにする。
        chartMaximum = series.flatMap(\.samples).compactMap(\.value).max() ?? 0
    }

    var small: Bool { family == .systemSmall }
    var large: Bool { family == .systemLarge }
    var content: WidgetContent { entry.content }
    var isRefreshing: Bool { entry.snapshot?.isRefreshing(at: entry.date) == true }
    var showsSuccess: Bool { !isRefreshing && entry.snapshot?.showsSuccess(at: entry.date) == true }
    var palette: AccentPalette {
        switch content {
        case .balance, .daily: entry.accentColors.dailyChart
        case .monthly: entry.accentColors.monthlyChart
        case .billing: entry.accentColors.billingChart
        }
    }

    func lineName(_ service: WidgetServiceSnapshot) -> String {
        guard (entry.snapshot?.services.count ?? 0) > 1 else { return service.serviceName }
        let suffix = service.phoneSuffix.map { " · \($0)" } ?? ""
        return "回線\(service.number)\(suffix)"
    }

    func period(_ item: WidgetSeries) -> String {
        switch content {
        case .balance, .daily: "今日"
        case .monthly: "今月"
        case .billing: item.samples.last?.id ?? "請求額"
        }
    }

    func amount(_ value: Double?) -> String {
        guard let value else { return "—" }
        switch content {
        case .balance, .daily:
            if value >= 1024 { return String(format: "%.2f GB", value / 1024) }
            if value > 0 && value < 1 { return "1 MB未満" }
            return String(format: "%.0f MB", value)
        case .monthly:
            return String(format: "%.2f GB", value)
        case .billing:
            return "¥" + value.formatted(.number.precision(.fractionLength(0)))
        }
    }
}

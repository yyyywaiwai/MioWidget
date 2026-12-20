import Foundation

enum UsageChartDefault: String, Codable, CaseIterable { case monthly, daily }

enum WidgetHighSpeedVisibility: String, CaseIterable {
    case appSetting = "アプリ設定を使用"
    case show = "表示"
    case hide = "非表示"

    init(selection: String?) {
        self = selection.flatMap(Self.init(rawValue:)) ?? .appSetting
    }

    func resolve(appSetting: Bool) -> Bool {
        switch self {
        case .appSetting: appSetting
        case .show: true
        case .hide: false
        }
    }
}

struct DisplayPreferences: Codable, Equatable {
    var homeLineID: String?
    var defaultUsageChart: UsageChartDefault = .monthly
    var showsLowSpeedUsage = false
    var showsBillingChart = false
    var showsWidgetHighSpeedToggle = false
    var hidePhoneOnScreenshot = true

    static let store = DefaultsStore<Self>("display.preferences.v1")
    static let `default` = DisplayPreferences()

    // 回線の有無は契約一覧で判定する。履歴の欠測時には他の回線を合算しない。
    mutating func reconcileHomeLine(with top: TrafficSummary?) {
        if let homeLineID, top?.serviceInfoList.contains(where: { $0.id == homeLineID }) != true {
            self.homeLineID = nil
        }
    }

    func homeLines<Line: Identifiable>(from lines: [Line]) -> [Line] where Line.ID == String {
        guard let homeLineID else { return lines }
        return lines.filter { $0.id == homeLineID }
    }
}

extension DisplayPreferences {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        homeLineID = try values.decodeIfPresent(String.self, forKey: .homeLineID)
        defaultUsageChart = try values.decodeIfPresent(UsageChartDefault.self, forKey: .defaultUsageChart) ?? defaultUsageChart
        showsLowSpeedUsage = try values.decodeIfPresent(Bool.self, forKey: .showsLowSpeedUsage) ?? showsLowSpeedUsage
        showsBillingChart = try values.decodeIfPresent(Bool.self, forKey: .showsBillingChart) ?? showsBillingChart
        showsWidgetHighSpeedToggle = try values.decodeIfPresent(Bool.self, forKey: .showsWidgetHighSpeedToggle)
            ?? showsWidgetHighSpeedToggle
        hidePhoneOnScreenshot = try values.decodeIfPresent(Bool.self, forKey: .hidePhoneOnScreenshot) ?? hidePhoneOnScreenshot
    }
}

import SwiftUI

struct AccentColorSettings: Codable, Equatable {
    var monthlyChart: AccentPalette = .ocean
    var dailyChart: AccentPalette = .sakura
    var billingChart: AccentPalette = .ocean
    var widgetRingNormal: AccentPalette = .forest
    var widgetRingWarning50: AccentPalette = .citrus
    var widgetRingWarning20: AccentPalette = .sunset
    var usageAlertWarning: AccentPalette = .sunset

    static let `default` = AccentColorSettings()

    static let store = DefaultsStore<Self>("accentColor.preferences.v2")

    static func load() -> Self {
        if let saved = store.load() { return saved }
        let defaults = AppGroup.userDefaults ?? .standard
        guard let raw = defaults.string(forKey: "accentColor.preference"),
              let color = AccentPalette(rawValue: raw == "mioBlue" ? "ocean" : raw) else { return .default }
        let migrated = Self(monthlyChart: color, dailyChart: color, billingChart: color, widgetRingNormal: color,
                            widgetRingWarning50: color, widgetRingWarning20: color, usageAlertWarning: color)
        store.save(migrated)
        return migrated
    }

    subscript(_ period: UsageChartDefault) -> AccentPalette { period == .monthly ? monthlyChart : dailyChart }

    func widgetRingColors(for ratio: Double) -> [Color] {
        let palette = ratio <= 0.2 ? widgetRingWarning20 : ratio <= 0.5 ? widgetRingWarning50 : widgetRingNormal
        return palette.chartGradient.map { $0.opacity(0.98) }
    }
}

extension AccentColorSettings {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        monthlyChart = try values.decode(AccentPalette.self, forKey: .monthlyChart)
        dailyChart = try values.decode(AccentPalette.self, forKey: .dailyChart)
        widgetRingNormal = try values.decode(AccentPalette.self, forKey: .widgetRingNormal)
        widgetRingWarning50 = try values.decode(AccentPalette.self, forKey: .widgetRingWarning50)
        widgetRingWarning20 = try values.decode(AccentPalette.self, forKey: .widgetRingWarning20)
        // 初期の v2 には請求とアラートの色がない。
        billingChart = try values.decodeIfPresent(AccentPalette.self, forKey: .billingChart) ?? billingChart
        usageAlertWarning = try values.decodeIfPresent(AccentPalette.self, forKey: .usageAlertWarning) ?? usageAlertWarning
    }
}

import AppIntents
import WidgetKit

struct RemainingDataConfigurationIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "IIJmio"
    static var description = IntentDescription("IIJmioのデータ残量を表示します。")

    @Parameter(title: "月別グラフカラー", default: .appSetting) var monthlyChartColor: WidgetAccentColor
    @Parameter(title: "日別グラフカラー", default: .appSetting) var dailyChartColor: WidgetAccentColor
    @Parameter(title: "請求額グラフカラー", default: .appSetting) var billingChartColor: WidgetAccentColor
    @Parameter(title: "ウィジェット円カラー (通常)", default: .appSetting) var widgetRingColor: WidgetAccentColor
    @Parameter(title: "ウィジェット円カラー (50%以下警告)", default: .appSetting) var widgetWarning50Color: WidgetAccentColor
    @Parameter(title: "ウィジェット円カラー (20%以下警告)", default: .appSetting) var widgetWarning20Color: WidgetAccentColor

    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$monthlyChartColor
            \.$dailyChartColor
            \.$billingChartColor
            \.$widgetRingColor
            \.$widgetWarning50Color
            \.$widgetWarning20Color
        }
    }

    var accentSettings: AccentColorSettings {
        let base = AccentColorSettings.load()
        return AccentColorSettings(monthlyChart: monthlyChartColor.resolve(base.monthlyChart),
                                   dailyChart: dailyChartColor.resolve(base.dailyChart),
                                   billingChart: billingChartColor.resolve(base.billingChart),
                                   widgetRingNormal: widgetRingColor.resolve(base.widgetRingNormal),
                                   widgetRingWarning50: widgetWarning50Color.resolve(base.widgetRingWarning50),
                                   widgetRingWarning20: widgetWarning20Color.resolve(base.widgetRingWarning20),
                                   usageAlertWarning: base.usageAlertWarning)
    }
}

enum WidgetAccentColor: String, AppEnum {
    case appSetting, ocean, mint, grape, sunset, graphite, forest, sakura, citrus, midnight, sand

    func resolve(_ fallback: AccentPalette) -> AccentPalette { AccentPalette(rawValue: rawValue) ?? fallback }

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "アクセントカラー"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .appSetting: "アプリ設定を使用", .ocean: "オーシャン", .mint: "ミント", .grape: "グレープ",
        .sunset: "サンセット", .graphite: "グラファイト", .forest: "フォレスト", .sakura: "サクラ",
        .citrus: "シトラス", .midnight: "ミッドナイト", .sand: "サンド"
    ]
}

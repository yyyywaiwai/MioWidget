import AppIntents
import WidgetKit

struct RemainingDataConfigurationIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "IIJmio"
    static var description = IntentDescription("IIJmioの残量や使用量、請求額を表示します。")

    // iOS 26.5 でも編集内容がタイムラインに届くように、選択値は String と回線 ID の配列で渡す。
    @Parameter(title: "表示データ", optionsProvider: WidgetContentOptions()) var displayData: String
    @Parameter(title: "表示回線", optionsProvider: WidgetLineOptions()) var selectedLines: [String]?

    var content: WidgetContent { WidgetContent(rawValue: displayData) ?? .balance }

    @Parameter(title: "月別グラフカラー", default: .appSetting) var monthlyChartColor: WidgetAccentColor
    @Parameter(title: "日別グラフカラー", default: .appSetting) var dailyChartColor: WidgetAccentColor
    @Parameter(title: "請求額グラフカラー", default: .appSetting) var billingChartColor: WidgetAccentColor
    @Parameter(title: "リングの色", default: .appSetting) var widgetRingColor: WidgetAccentColor
    @Parameter(title: "残量50%以下", default: .appSetting) var widgetWarning50Color: WidgetAccentColor
    @Parameter(title: "残量20%以下", default: .appSetting) var widgetWarning20Color: WidgetAccentColor

    static var parameterSummary: some ParameterSummary {
        // App Intents のメタデータ抽出には rawValue の参照ではなく文字列リテラルが必要。
        Switch(\.$displayData) {
            Case("請求額（契約全体）") {
                Summary {
                    \.$displayData
                    \.$billingChartColor
                }
            }
            Case("月別使用量（5か月）") {
                Summary {
                    \.$displayData
                    \.$selectedLines
                    \.$monthlyChartColor
                }
            }
            Case("日別使用量（7日間）") {
                Summary {
                    \.$displayData
                    \.$selectedLines
                    \.$dailyChartColor
                }
            }
            DefaultCase {
                Summary {
                    \.$displayData
                    \.$selectedLines
                    \.$widgetRingColor
                    \.$widgetWarning50Color
                    \.$widgetWarning20Color
                    \.$dailyChartColor
                }
            }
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

enum WidgetContent: String, CaseIterable {
    case balance = "残量と今日の使用量"
    case daily = "日別使用量（7日間）"
    case monthly = "月別使用量（5か月）"
    case billing = "請求額（契約全体）"
}

struct WidgetContentOptions: DynamicOptionsProvider {
    func results() async throws -> [String] { WidgetContent.allCases.map(\.rawValue) }
    func defaultResult() async -> String? { WidgetContent.balance.rawValue }
}

struct WidgetLineOptions: DynamicOptionsProvider {
    func results() async throws -> IntentItemCollection<String> {
        let lines = AppGroup.snapshot.load()?.services ?? []
        let items = lines.filter { !$0.id.isEmpty }.map { service in
            let suffix = service.phoneSuffix.map { "（末尾\($0)）" } ?? ""
            return IntentItem(service.id, title: "回線\(service.number)\(suffix)", subtitle: "\(service.serviceName)")
        }
        return IntentItemCollection(sections: [
            IntentItemSection("小・ロック画面は1回線、横長は2回線、大は4回線まで", items: items)
        ])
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

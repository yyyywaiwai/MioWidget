import AppIntents
import WidgetKit

protocol DataWidgetOptions {
    var lineIDs: [String] { get }
    var content: WidgetContent { get }
    var accentSettings: AccentColorSettings { get }
    var highSpeedSwitch: String? { get }
}

extension DataWidgetOptions {
    var showsHighSpeedToggle: Bool {
        let preferences = DisplayPreferences.store.load() ?? .default
        return WidgetHighSpeedVisibility(selection: highSpeedSwitch).resolve(appSetting: preferences.showsWidgetHighSpeedToggle)
    }
}

// iOS 26.5 では AppEnum の選択が編集画面に保存されても、タイムラインには初期値が届くため String で渡す。
struct WidgetSwitchOptions: DynamicOptionsProvider {
    func results() async throws -> [String] { WidgetHighSpeedVisibility.allCases.map(\.rawValue) }
    func defaultResult() async -> String? { WidgetHighSpeedVisibility.appSetting.rawValue }
}

struct HighSpeedConfigurationIntent: WidgetConfigurationIntent, DataWidgetOptions {
    static var title: LocalizedStringResource = "高速通信の切り替え"
    @Parameter(title: "切替回線", optionsProvider: HighSpeedLineOptions()) var lineID: String?
    @Parameter(title: "高速通信スイッチ", optionsProvider: WidgetSwitchOptions()) var highSpeedSwitch: String?

    static var parameterSummary: some ParameterSummary {
        // お知らせと共用。ロック画面の切り替え専用ウィジェットは常に表示する。
        When(widgetFamily: .oneOf, [.accessoryCircular, .accessoryRectangular]) {
            Summary { \.$lineID }
        } otherwise: {
            Summary {
                \.$highSpeedSwitch
                \.$lineID
            }
        }
    }

    var lineIDs: [String] { lineID.map { [$0] } ?? [] }
    var content: WidgetContent { .balance }
    var accentSettings: AccentColorSettings { .default }
}

@available(iOS 18.0, *)
struct HighSpeedControlConfigurationIntent: ControlConfigurationIntent {
    static var title: LocalizedStringResource = "高速通信の切り替え"
    @Parameter(title: "切替回線", optionsProvider: HighSpeedLineOptions()) var lineID: String?

    static var parameterSummary: some ParameterSummary {
        Summary { \.$lineID }
    }
}

struct RemainingDataConfigurationIntent: WidgetConfigurationIntent, DataWidgetOptions {
    static var title: LocalizedStringResource = "IIJmio"
    static var description = IntentDescription("IIJmioの残量や使用量、請求額を表示します。")

    // iOS 26.5 でも編集内容がタイムラインに届くように、選択値は String と回線 ID の配列で渡す。
    @Parameter(title: "表示データ", optionsProvider: WidgetContentOptions()) var displayData: String?
    @Parameter(title: "表示回線", optionsProvider: WidgetLineOptions()) var selectedLines: [String]?
    @Parameter(title: "高速通信スイッチ", optionsProvider: WidgetSwitchOptions()) var highSpeedSwitch: String?
    @Parameter(title: "切替回線", optionsProvider: HighSpeedLineOptions()) var billingLineID: String?

    var content: WidgetContent { displayData.flatMap(WidgetContent.init(rawValue:)) ?? .balance }
    var lineIDs: [String] {
        if content == .billing { return billingLineID.map { [$0] } ?? [] }
        return selectedLines ?? []
    }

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
                When(widgetFamily: .oneOf, [.systemSmall, .systemMedium, .systemLarge]) {
                    Summary {
                        \.$displayData
                        \.$highSpeedSwitch
                        \.$billingLineID
                        \.$billingChartColor
                    }
                } otherwise: {
                    Summary {
                        \.$displayData
                        \.$billingChartColor
                    }
                }
            }
            Case("月別使用量（5か月）") {
                When(widgetFamily: .oneOf, [.systemSmall, .systemMedium, .systemLarge]) {
                    Summary {
                        \.$displayData
                        \.$selectedLines
                        \.$highSpeedSwitch
                        \.$monthlyChartColor
                    }
                } otherwise: {
                    Summary {
                        \.$displayData
                        \.$selectedLines
                        \.$monthlyChartColor
                    }
                }
            }
            Case("日別使用量（7日間）") {
                When(widgetFamily: .oneOf, [.systemSmall, .systemMedium, .systemLarge]) {
                    Summary {
                        \.$displayData
                        \.$selectedLines
                        \.$highSpeedSwitch
                        \.$dailyChartColor
                    }
                } otherwise: {
                    Summary {
                        \.$displayData
                        \.$selectedLines
                        \.$dailyChartColor
                    }
                }
            }
            DefaultCase {
                When(widgetFamily: .oneOf, [.systemSmall, .systemMedium, .systemLarge]) {
                    Summary {
                        \.$displayData
                        \.$selectedLines
                        \.$highSpeedSwitch
                        \.$widgetRingColor
                        \.$widgetWarning50Color
                        \.$widgetWarning20Color
                        \.$dailyChartColor
                    }
                } otherwise: {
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
    static var items: [IntentItem<String>] {
        let lines = AppGroup.snapshot.load()?.services ?? []
        return lines.filter { !$0.id.isEmpty }.map { service in
            let suffix = service.phoneSuffix.map { "（末尾\($0)）" } ?? ""
            return IntentItem(service.id, title: "回線\(service.number)\(suffix)", subtitle: "\(service.serviceName)")
        }
    }

    func results() async throws -> IntentItemCollection<String> {
        IntentItemCollection(sections: [
            IntentItemSection("小・ロック画面は1回線、横長は2回線、大は4回線まで", items: Self.items)
        ])
    }
}

struct HighSpeedLineOptions: DynamicOptionsProvider {
    func results() async throws -> IntentItemCollection<String> {
        return IntentItemCollection(sections: [
            IntentItemSection("高速通信を切り替える回線", items: WidgetLineOptions.items)
        ])
    }

    func defaultResult() async -> String? {
        AppGroup.snapshot.load()?.highSpeedService(id: nil)?.id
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

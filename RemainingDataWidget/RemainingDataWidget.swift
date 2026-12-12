import SwiftUI
import WidgetKit

@main
struct RemainingDataWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.remainingData, intent: RemainingDataConfigurationIntent.self,
                               provider: RemainingDataProvider()) { entry in
            RemainingDataWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("IIJmio データ残量・使用量")
        .description("回線ごとの残量と今日の使用量、日別・月別のグラフ、契約全体の請求額から選べます。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular,
                            .accessoryInline, .accessoryRectangular])
    }
}

private struct RemainingDataWidgetEntryView: View {
    let entry: RemainingDataEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let presentation = RemainingDataPresentation(entry: entry, family: family)
        Group {
            // ロック画面にはボタンを配置せず、タップでアプリを起動する。
            switch family {
            case .accessoryCircular: presentation.circular
            case .accessoryInline: presentation.inline
            case .accessoryRectangular: presentation.rectangular
            default: presentation.home
            }
        }
        .privacySensitive()
        .containerBackground(.background, for: .widget)
    }
}

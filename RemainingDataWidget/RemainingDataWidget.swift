import SwiftUI
import WidgetKit

@main
struct RemainingDataWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.remainingData, intent: RemainingDataConfigurationIntent.self,
                               provider: RemainingDataProvider()) { entry in
            RemainingDataWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("データ残量")
        .description("IIJmioの残りデータ容量を表示します。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryInline, .accessoryRectangular])
    }
}

private struct RemainingDataWidgetEntryView: View {
    let entry: RemainingDataEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let presentation = RemainingDataPresentation(entry: entry)
        Group {
            // ロック画面にはボタンを配置せず、タップでアプリを起動する。
            switch family {
            case .accessoryCircular: presentation.circular
            case .accessoryInline: presentation.inline
            case .accessoryRectangular: presentation.rectangular
            default: presentation.home(small: family == .systemSmall)
            }
        }
        .containerBackground(.fill, for: .widget)
    }
}

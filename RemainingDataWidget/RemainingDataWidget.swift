import SwiftUI
import WidgetKit

@main
struct MioWidgetBundle: WidgetBundle {
    var body: some Widget {
        RemainingDataWidget()
        MioHighSpeedWidget()
        MioAnnouncementsWidget()
        if #available(iOS 18.0, *) {
            MioHighSpeedControl()
        }
    }
}

struct RemainingDataWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.remainingData, intent: RemainingDataConfigurationIntent.self,
                               provider: RemainingDataProvider()) { entry in
            RemainingDataWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("IIJmio データ残量・使用量")
        .description("残量、日別・月別の使用量、請求額を表示します。ホーム画面では高速通信スイッチも追加できます。")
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
            // ロック画面の既存表示はタップでアプリを開き、高速通信の操作は専用ウィジェットに分ける。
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

import SwiftUI
import WidgetKit

struct MioHighSpeedWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.highSpeed, intent: HighSpeedConfigurationIntent.self,
                               provider: RemainingDataProvider()) { entry in
            HighSpeedAccessoryView(entry: entry)
        }
        .configurationDisplayName("IIJmio 高速通信")
        .description("選んだ回線の高速通信をロック画面でオン・オフできます。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }
}

private struct HighSpeedAccessoryView: View {
    let entry: RemainingDataEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WidgetHighSpeedToggle(snapshot: entry.snapshot, date: entry.date, lineID: entry.lineIDs.first,
                              style: family == .accessoryCircular ? .circular : .rectangular)
            .privacySensitive()
            .containerBackground(.background, for: .widget)
    }
}

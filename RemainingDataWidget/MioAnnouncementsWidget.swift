import SwiftUI
import WidgetKit

struct MioAnnouncementsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKind.announcements, intent: HighSpeedConfigurationIntent.self,
                               provider: AnnouncementsProvider()) { entry in
            AnnouncementsView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("IIJmioのお知らせ")
        .description("見出しをタップして公式サイトで詳細を読めます。高速通信スイッチも追加できます。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct AnnouncementsEntry: TimelineEntry {
    let date: Date
    let feed: MioAnnouncementFeed?
    let failed: Bool
    let isMock: Bool
    let snapshot: WidgetSnapshot?
    let lineID: String?
}

private struct AnnouncementsProvider: AppIntentTimelineProvider {
    typealias Intent = HighSpeedConfigurationIntent

    func placeholder(in context: Context) -> AnnouncementsEntry {
        .init(date: Date(), feed: .sample, failed: false, isMock: true, snapshot: nil, lineID: nil)
    }

    func snapshot(for configuration: Intent, in context: Context) async -> AnnouncementsEntry {
        if context.isPreview {
            let sample = configuration.showsHighSpeedToggle ? WidgetSnapshot(payload: MockPayloadProvider.aggregatePayload()) : nil
            return .init(date: Date(), feed: .sample, failed: false, isMock: true, snapshot: sample, lineID: configuration.lineID)
        }
        let mock = (try? AppGroup.credentials.load()?.isMock) == true
        return .init(date: Date(), feed: mock ? .sample : MioAnnouncementsClient.shared.readCache(),
                     failed: false, isMock: mock, snapshot: configuration.showsHighSpeedToggle ? AppGroup.snapshot.load() : nil,
                     lineID: configuration.lineID)
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<AnnouncementsEntry> {
        if context.isPreview { return Timeline(entries: [await snapshot(for: configuration, in: context)], policy: .never) }
        let mock = (try? AppGroup.credentials.load()?.isMock) == true
        let client = MioAnnouncementsClient.shared
        let updated = try? await client.load(isMock: mock)
        let feed = updated ?? client.readCache()
        let now = Date()
        let retry = updated?.nextRefresh ?? now.addingTimeInterval(15 * 60)
        // 回線の状態は保存済みの値だけを使い、切り替え中の表示期限をほかのウィジェットと揃える。
        let lines = configuration.showsHighSpeedToggle ? AppGroup.snapshot.load() : nil
        let schedule = WidgetTimelineSchedule(snapshot: lines, now: now)
        let entries = schedule.entries.map {
            AnnouncementsEntry(date: $0.date, feed: feed, failed: updated == nil, isMock: mock,
                               snapshot: $0.snapshot, lineID: configuration.lineID)
        }
        return Timeline(entries: entries, policy: .after(retry))
    }
}

private struct AnnouncementsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AnnouncementsEntry
    private var small: Bool { family == .systemSmall }
    private var large: Bool { family == .systemLarge }

    var body: some View {
        let items = entry.feed?.items ?? []
        VStack(alignment: .leading, spacing: small ? 6 : 4) {
            HStack(spacing: 5) {
                Image(systemName: "megaphone.fill")
                    .foregroundStyle(.tint).widgetAccentable().accessibilityHidden(true)
                Text(small ? "お知らせ" : "IIJmioのお知らせ")
                Spacer(minLength: 0)
                if entry.failed, !items.isEmpty {
                    Text("前回分").font(.caption2).foregroundStyle(.secondary)
                }
                if !small { speedToggle }
            }
            .font(.system(size: small ? 13 : 15, weight: .bold))
            .lineLimit(1).minimumScaleFactor(0.75)

            if let first = items.first {
                if small {
                    Text(first.title).font(.subheadline.weight(.medium)).lineLimit(4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    ForEach(items.prefix(large ? 5 : 2)) { item in
                        if item.id != first.id { Divider() }
                        if let url = item.url {
                            Link(destination: url) { row(item) }
                        } else {
                            row(item)
                        }
                    }
                }
            } else {
                Text(entry.failed ? "取得できませんでした" : entry.feed == nil ? "取得中…" : "お知らせはありません")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if small {
                HStack(spacing: 0) {
                    if let item = items.first {
                        Text(item.dateLabel(short: true)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 3)
                    speedToggle
                }
            }
        }
        .widgetURL(entry.isMock ? nil : (small ? items.first?.url : nil) ?? MioAnnouncement.archiveURL)
    }

    @ViewBuilder private var speedToggle: some View {
        if entry.snapshot?.services.isEmpty == false {
            WidgetHighSpeedToggle(snapshot: entry.snapshot, date: entry.date, lineID: entry.lineID)
                .privacySensitive()
        }
    }

    private func row(_ item: MioAnnouncement) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(item.dateLabel(short: true))
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .lineLimit(1).frame(width: 38, alignment: .leading)
            Text(item.title)
                .font(.system(size: large ? 14 : 13, weight: .medium))
                .foregroundStyle(.primary).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

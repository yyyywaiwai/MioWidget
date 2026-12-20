import AppIntents
import WidgetKit

struct RemainingDataEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let accentColors: AccentColorSettings
    let content: WidgetContent
    let lineIDs: [String]
    let showsHighSpeedToggle: Bool
}

struct RemainingDataProvider<Intent: WidgetConfigurationIntent & DataWidgetOptions>: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> RemainingDataEntry {
        .init(date: Date(), snapshot: Self.previewSnapshot, accentColors: .default, content: .balance,
              lineIDs: [], showsHighSpeedToggle: false)
    }

    func snapshot(for configuration: Intent, in context: Context) async -> RemainingDataEntry {
        .init(date: Date(), snapshot: context.isPreview ? Self.previewSnapshot : AppGroup.snapshot.load(),
              accentColors: configuration.accentSettings, content: configuration.content,
              lineIDs: configuration.lineIDs, showsHighSpeedToggle: configuration.showsHighSpeedToggle)
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<RemainingDataEntry> {
        let snapshot = context.isPreview ? Self.previewSnapshot : await loadSnapshotForTimeline()
        let schedule = WidgetTimelineSchedule(snapshot: snapshot, now: Date())
        let accent = configuration.accentSettings
        let ids = configuration.lineIDs
        let showsHighSpeedToggle = configuration.showsHighSpeedToggle
        let entries = schedule.entries.map {
            RemainingDataEntry(date: $0.date, snapshot: $0.snapshot, accentColors: accent,
                               content: configuration.content, lineIDs: ids, showsHighSpeedToggle: showsHighSpeedToggle)
        }
        return Timeline(entries: entries, policy: .after(schedule.refreshDate))
    }

    private static var previewSnapshot: WidgetSnapshot? {
        WidgetSnapshot(payload: MockPayloadProvider.aggregatePayload())
    }

    private func loadSnapshotForTimeline() async -> WidgetSnapshot? {
        // ウィジェットの追加・編集やアプリの取得直後は、全構成で同じ最新データを使う。
        if let cached = AppGroup.snapshot.load(), cached.canSkipAutomaticRefresh(at: Date()) { return cached }
        await WidgetRefreshCoordinator.shared.refreshIfNeeded {
            // 別の構成が先に取得を終えた、または手動更新が始まった場合は通信しない。
            guard AppGroup.snapshot.load()?.canSkipAutomaticRefresh(at: Date()) != true else { return }
            _ = try await WidgetRefreshService().refreshAndLog(.widgetAutomatic)
            await WidgetUpdate.reloadControls()
        }
        return AppGroup.snapshot.load()
    }
}

import WidgetKit

struct RemainingDataEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let accentColors: AccentColorSettings
}

struct RemainingDataProvider: AppIntentTimelineProvider {
    typealias Intent = RemainingDataConfigurationIntent

    func placeholder(in context: Context) -> RemainingDataEntry {
        .init(date: Date(), snapshot: .placeholder, accentColors: AccentColorSettings.load())
    }

    func snapshot(for configuration: Intent, in context: Context) async -> RemainingDataEntry {
        if context.isPreview { return placeholder(in: context) }
        let snapshot = AppGroup.snapshot.load()
        return .init(date: snapshot?.fetchedAt ?? Date(), snapshot: snapshot,
                     accentColors: configuration.accentSettings)
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<RemainingDataEntry> {
        let snapshot = context.isPreview ? nil : await loadSnapshotForTimeline()
        let schedule = WidgetTimelineSchedule(snapshot: snapshot, now: Date())
        let accent = context.isPreview ? AccentColorSettings.load() : configuration.accentSettings
        let entries = schedule.entries.map {
            RemainingDataEntry(date: $0.date, snapshot: context.isPreview ? .placeholder : $0.snapshot, accentColors: accent)
        }
        return Timeline(entries: entries, policy: .after(schedule.refreshDate))
    }

    private func loadSnapshotForTimeline() async -> WidgetSnapshot? {
        let cached = AppGroup.snapshot.load()
        guard cached?.isRefreshing != true else { return cached }
        let payload = try? await WidgetRefreshService().refreshAndLog(.widgetAutomatic)
        return payload.flatMap { WidgetSnapshot(payload: $0, fallback: cached) } ?? AppGroup.snapshot.load()
    }
}

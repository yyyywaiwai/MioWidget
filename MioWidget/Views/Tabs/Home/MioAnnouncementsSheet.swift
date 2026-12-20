import SwiftUI
import WidgetKit

struct MioAnnouncementsSheet: View {
    let isMock: Bool
    @Environment(\.scenePhase) private var scenePhase
    @State private var feed: MioAnnouncementFeed?
    @State private var isLoading = false
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let items = isMock ? MioAnnouncementFeed.sample.items : feed?.items ?? []
        let shouldRefresh = !isMock && scenePhase == .active
        NavigationStack {
            List {
                if failed && !items.isEmpty {
                    Label("更新できなかったため、前回のお知らせを表示しています。", systemImage: "exclamationmark.circle")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(items) { item in
                    announcement(item)
                }
            }
            .overlay {
                if items.isEmpty {
                    if failed {
                        ContentUnavailableView {
                            Label("お知らせを取得できませんでした", systemImage: "wifi.exclamationmark")
                        } actions: {
                            Button("再読み込み") { Task { await refresh(force: true) } }
                        }
                    } else if isLoading || feed == nil {
                        ProgressView("お知らせを取得中…")
                    } else {
                        ContentUnavailableView("現在、お知らせはありません", systemImage: "bell")
                    }
                }
            }
            .navigationTitle("IIJmioのお知らせ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("閉じる") { dismiss() }
                }
            }
            .refreshable { await refresh(force: true) }
            .task(id: shouldRefresh) {
                if shouldRefresh { await refresh() }
            }
        }
    }

    @ViewBuilder private func announcement(_ item: MioAnnouncement) -> some View {
        let content = HStack(spacing: AppSpacing.md) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(item.dateLabel(short: false)).font(.caption).foregroundStyle(.secondary)
                Text(item.title).font(.body).foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if item.url != nil {
                Image(systemName: "arrow.up.right").font(.footnote.bold())
                    .foregroundStyle(.tint).accessibilityHidden(true)
            }
        }
        .padding(.vertical, AppSpacing.sm)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        if let url = item.url {
            Link(destination: url) { content }.buttonStyle(.plain)
                .accessibilityHint("IIJmioのサイトで開きます")
        } else {
            content
        }
    }

    private func refresh(force: Bool = false) async {
        guard !isMock, !isLoading else { return }
        let client = MioAnnouncementsClient.shared
        let previous = client.readCache() ?? feed
        feed = previous
        failed = false
        isLoading = true
        defer { isLoading = false }
        do {
            let updated = try await client.load(isMock: isMock, force: force)
            try Task.checkCancellation()
            feed = updated
            if previous != updated {
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.announcements)
            }
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }
}

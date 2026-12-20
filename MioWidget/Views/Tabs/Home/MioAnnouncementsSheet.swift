import SwiftUI
import WidgetKit

struct MioAnnouncementsSheet: View {
    let isMock: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @State private var feed: MioAnnouncementFeed?
    @State private var isLoading = false
    @State private var failed = false
    @State private var query = ""

    var body: some View {
        let shown = isMock ? MioAnnouncementFeed.sample : feed
        let items = shown?.items ?? []
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = keyword.isEmpty ? items : items.filter { $0.title.localizedStandardContains(keyword) }
        let shouldRefresh = !isMock && scenePhase == .active
        let now = Date()
        NavigationStack {
            List {
                if items.isEmpty {
                    if !failed && (isLoading || feed == nil) { placeholder(now: now) }
                } else {
                    if failed && keyword.isEmpty { staleNotice }
                    ForEach(MioAnnouncement.groupedByMonth(matches), id: \.title) { group in
                        Section(group.title) {
                            ForEach(group.items) { AnnouncementRow(item: $0, now: now) }
                        }
                    }
                    if keyword.isEmpty, !isMock, let archiveURL = MioAnnouncement.archiveURL {
                        archiveSection(archiveURL, fetchedAt: shown?.fetchedAt)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .overlay { emptyState(items: items, matches: matches, keyword: keyword) }
            .searchable(text: $query, prompt: "お知らせを検索")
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
        .opensWebLinksInApp()
    }

    // MARK: - Sections

    private var staleNotice: some View {
        Section {
            Label {
                Text("更新できなかったため、前回取得したお知らせを表示しています。下に引っ張ると再読み込みします。")
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    private func placeholder(now: Date) -> some View {
        Section {
            ForEach(MioAnnouncementFeed.sample.items) { AnnouncementRow(item: $0, now: now) }
        } header: {
            Text("お知らせを取得中…")
        }
        .redacted(reason: .placeholder)
        .allowsHitTesting(false)
    }

    private func archiveSection(_ url: URL, fetchedAt: Date?) -> some View {
        Section {
            Link(destination: url) {
                Label("過去のお知らせをすべて見る", systemImage: "safari")
            }
            .accessibilityHint("アプリ内のブラウザで IIJmio のサイトを開きます")
        } footer: {
            if let fetchedAt {
                Text("\(Self.fetchedAtFormatter.string(from: fetchedAt)) に取得")
            }
        }
    }

    @ViewBuilder
    private func emptyState(items: [MioAnnouncement], matches: [MioAnnouncement], keyword: String) -> some View {
        if items.isEmpty {
            if failed {
                ContentUnavailableView {
                    Label("お知らせを取得できませんでした", systemImage: "wifi.exclamationmark")
                } description: {
                    Text("通信状態を確認して、もう一度お試しください。")
                } actions: {
                    Button("再読み込み") { Task { await refresh(force: true) } }
                        .buttonStyle(.borderedProminent)
                }
            } else if !isLoading && feed != nil {
                ContentUnavailableView("現在、お知らせはありません", systemImage: "bell.slash")
            }
        } else if matches.isEmpty && !keyword.isEmpty {
            ContentUnavailableView.search(text: keyword)
        }
    }

    private static let fetchedAtFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.timeZone = UsageDateLabel.calendar.timeZone
        formatter.dateFormat = "M月d日 H:mm"
        return formatter
    }()

    // MARK: - Loading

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

// MARK: - Row

private struct AnnouncementRow: View {
    let item: MioAnnouncement
    let now: Date
    @Environment(\.openURL) private var openURL
    @ScaledMetric(relativeTo: .title3) private var badgeWidth: CGFloat = 44

    var body: some View {
        if let url = item.url {
            Button { openURL(url) } label: { content }
                .accessibilityAddTraits(.isLink)
                .accessibilityHint("アプリ内のブラウザで記事を開きます")
                .contextMenu { menu(url) }
        } else {
            content
        }
    }

    // ボタンの中では `.primary` がアクセントカラーになるため、文字色は Color で指定する。
    // 新着は日付の色だけで示し、行の中でアクセントカラーを重ねない。
    private var content: some View {
        let headline = item.headline
        let isNew = item.isNew(now: now)
        let recent = item.recentDateLabel(now: now)
        return HStack(alignment: .center, spacing: AppSpacing.md) {
            dateBadge(isNew: isNew)
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(headline.text)
                    .font(.body)
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if !headline.tags.isEmpty || recent != nil {
                    HStack(spacing: AppSpacing.sm) {
                        ForEach(headline.tags, id: \.self) { AnnouncementTag(text: $0) }
                        if let recent {
                            Text(recent).font(.caption).foregroundStyle(Color.secondary)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, AppSpacing.xs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(headline, isNew: isNew))
    }

    private func dateBadge(isNew: Bool) -> some View {
        VStack(spacing: 0) {
            Text("\(UsageDateLabel.calendar.component(.day, from: item.publishedAt))")
                .font(.system(.title3, design: .rounded, weight: .semibold))
                .monospacedDigit()
            Text(item.weekdayLabel)
                .font(.caption2.weight(.medium))
                .foregroundStyle(isNew ? Color.accentColor : Color.secondary)
        }
        .foregroundStyle(isNew ? Color.accentColor : Color.primary)
        .frame(width: badgeWidth)
        .padding(.vertical, AppSpacing.sm)
        .background(isNew ? Color.accentColor.opacity(0.14) : Color(.tertiarySystemFill),
                    in: RoundedRectangle(cornerRadius: AppRadius.sm, style: .continuous))
    }

    @ViewBuilder private func menu(_ url: URL) -> some View {
        Button("Safari で開く", systemImage: "safari") { UIApplication.shared.open(url) }
        Button("リンクをコピー", systemImage: "doc.on.doc") { UIPasteboard.general.url = url }
        ShareLink(item: url, subject: Text(item.title)) {
            Label("共有", systemImage: "square.and.arrow.up")
        }
    }

    private func accessibilityText(_ headline: (tags: [String], text: String), isNew: Bool) -> String {
        ((isNew ? ["新着"] : []) + headline.tags + [headline.text, item.dateLabel(short: false)])
            .joined(separator: "、")
    }
}

/// 見出しから分けた「更新」などの印。色は緊急性のある語だけに付ける。
private struct AnnouncementTag: View {
    let text: String

    var body: some View {
        let urgent = ["重要", "緊急", "障害"].contains(where: text.contains)
        Text(text)
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .foregroundStyle(urgent ? Color.red : Color.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(urgent ? Color.red.opacity(0.12) : Color(.tertiarySystemFill),
                        in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

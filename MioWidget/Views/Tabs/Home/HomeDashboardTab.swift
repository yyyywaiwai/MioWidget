import SwiftUI

struct HomeDashboardTab: View {
    @Bindable var viewModel: AppViewModel
    let presentOnboarding: () -> Void
    let showBilling: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    var body: some View {
        Group {
            if let payload = viewModel.payload {
                GeometryReader { viewport in
                    dashboard(payload, in: viewport.size)
                }
            } else {
                EmptyStateView(title: "データがありません",
                               message: "ログイン情報を設定すると、回線ごとのデータ残量を確認できます。",
                               systemImage: "antenna.radiowaves.left.and.right.slash") {
                    Button("ログイン情報を設定", action: presentOnboarding).buttonStyle(.borderedProminent)
                    Button("最新取得", action: viewModel.refreshManually)
                }
            }
        }
        .background(DashboardBackground())
    }

    private func dashboard(_ payload: AggregatePayload, in size: CGSize) -> some View {
        let preferences = viewModel.displayPreferences
        let lines = payload.top.serviceInfoList
        let visible = preferences.homeLines(from: lines)
        // ナビゲーションバーとタブバーを除いた高さで判断する。横向きではグラフを右側に置く。
        let availableHeight = size.height / max(1, textScale)
        let compact = availableHeight < 650
        let inlineBill = availableHeight < 500 && !dynamicTypeSize.isAccessibilitySize
        let split = inlineBill && size.width >= 540
        let arrangement = chartArrangement(in: size, split: split)
        let gap = arrangement == .condensedPicker ? AppSpacing.xs : (compact ? AppSpacing.sm : AppSpacing.md)
        let inset = sizeClass == .regular ? AppSpacing.xxl : AppSpacing.lg
        let contentWidth = size.width - inset * 2
        let lineWidth = split ? (contentWidth - gap) / 2 : contentWidth
        let layout = split ? AnyLayout(HStackLayout(alignment: .top, spacing: gap))
                           : AnyLayout(VStackLayout(spacing: gap))
        return ScrollView {
            layout {
                VStack(spacing: gap) {
                    HStack(spacing: gap) {
                        lineHeader(lines, fetchedAt: payload.fetchedAt, inline: inlineBill)
                        if inlineBill, let latest = payload.bill.latestEntry {
                            billShortcut(latest, compact: compact, inline: true)
                        }
                    }
                    lineCards(visible, in: payload.top, compact: compact, width: lineWidth)
                    if !inlineBill, let latest = payload.bill.latestEntry {
                        billShortcut(latest, compact: compact)
                    }
                }
                .frame(width: split ? lineWidth : nil)
                .fixedSize(horizontal: false, vertical: true)

                UsageChartSwitcher(monthly: preferences.homeLines(from: payload.monthlyUsage),
                                   daily: preferences.homeLines(from: payload.dailyUsageWithHistory),
                                   accentColors: viewModel.accentColors, alerts: viewModel.usageAlertSettings,
                                   selection: $viewModel.displayPreferences.defaultUsageChart,
                                   compact: compact, arrangement: arrangement)
            }
            .padding(.horizontal, inset)
            .padding(.vertical, inlineBill ? AppSpacing.xs : gap)
            // グラフに残りの高さを渡す。文字拡大時は最小表示高を確保してスクロールを許す。
            .frame(idealHeight: dynamicTypeSize.isAccessibilitySize ? nil : size.height, alignment: .top)
        }
        .refreshable { await viewModel.refresh() }
    }

    private func chartArrangement(in size: CGSize, split: Bool) -> UsageChartSwitcher.Arrangement {
        guard !dynamicTypeSize.isAccessibilitySize else { return .picker }
        // 表示を拡大した小型端末では期間ボタンをグラフの見出しと兼用する。
        if size.height < (split ? 230 : 470) { return .condensedPicker }
        guard sizeClass == .regular, !split else { return .picker }
        if size.width >= 760 && size.width > size.height { return .sideBySide }
        return size.height >= 820 ? .stacked : .picker
    }

    private func lineHeader(_ lines: [TrafficSummary.ServiceInfo], fetchedAt: Date, inline: Bool) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: AppSpacing.sm))
            : AnyLayout(HStackLayout(spacing: AppSpacing.sm))
        return layout {
            if inline && lines.count > 1 {
                linePicker(lines, fetchedAt: fetchedAt)
            } else {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text("登録回線").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    updatedAt(fetchedAt)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if lines.count > 1 { linePicker(lines) }
            }
        }
        .padding(.horizontal, AppSpacing.xs)
    }

    private func updatedAt(_ date: Date) -> some View {
        ViewThatFits(in: .horizontal) {
            Text("\(date, format: .dateTime.month().day().hour().minute()) 更新")
            Text("\(date, format: .dateTime.month(.twoDigits).day().hour().minute())")
            Text("\(date, format: .dateTime.hour().minute()) 更新")
        }
        .font(.footnote).foregroundStyle(.secondary)
        .lineLimit(1).minimumScaleFactor(0.75)
    }

    @ViewBuilder private func lineCards(_ visible: [TrafficSummary.ServiceInfo], in top: TrafficSummary,
                                        compact: Bool, width: CGFloat) -> some View {
        let columns = dynamicTypeSize.isAccessibilitySize ? 1 : max(1, Int(width / 340))
        if visible.count <= columns {
            HStack(spacing: AppSpacing.md) {
                ForEach(visible) { lineCard($0, in: top, compact: compact) }
            }
        } else {
            // 全回線の集計は維持し、収まらない回線カードだけを横に送る。
            ScrollView(.horizontal) {
                HStack(spacing: AppSpacing.md) {
                    ForEach(visible) { info in
                        lineCard(info, in: top, compact: compact)
                            .containerRelativeFrame(.horizontal, count: columns, spacing: AppSpacing.md)
                    }
                }
                .scrollTargetLayout()
            }
            .safeAreaPadding(.trailing, AppSpacing.xxl)
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
        }
    }

    private func lineCard(_ info: TrafficSummary.ServiceInfo, in top: TrafficSummary, compact: Bool) -> some View {
        let index = top.serviceInfoList.firstIndex { $0.id == info.id } ?? 0
        let state = viewModel.state
        return ServiceInfoCard(info: info, lineNumber: index + 1, accentColors: viewModel.accentColors,
                               hidePhoneOnScreenshot: viewModel.displayPreferences.hidePhoneOnScreenshot,
                               compact: compact, pendingHighSpeed: state.pendingHighSpeed(for: info.id)) { enabled in
            Task { await viewModel.refresh(.highSpeed(lineID: info.id, enabled: enabled)) }
        }
        .disabled(state.isLoading || top.switchableLine(id: info.id) == nil)
    }

    private func linePicker(_ lines: [TrafficSummary.ServiceInfo], fetchedAt: Date? = nil) -> some View {
        let selectedIndex = lines.firstIndex { $0.id == viewModel.displayPreferences.homeLineID }
        let title = selectedIndex.map { "回線\($0 + 1)" } ?? "全回線"
        return Menu {
            Picker("表示する回線", selection: $viewModel.displayPreferences.homeLineID) {
                Text("全回線").tag(String?.none)
                ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                    let suffix = line.phoneSuffix.map { "（末尾\($0)）" } ?? ""
                    Text("回線\(index + 1)\(suffix)・\(line.displayPlanName)").tag(Optional(line.id))
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                    if let fetchedAt { updatedAt(fetchedAt) }
                }
                Image(systemName: "chevron.up.chevron.down").font(.caption.bold())
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, AppSpacing.lg)
            .frame(minHeight: 44)
            .dashboardControl()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("表示する回線")
        .accessibilityValue(fetchedAt.map {
            Text("\(title)、\($0, format: .dateTime.month().day().hour().minute()) 更新")
        } ?? Text(title))
    }

    private func billShortcut(_ entry: BillSummaryResponse.BillEntry, compact: Bool, inline: Bool = false) -> some View {
        Button(action: showBilling) {
            LabeledContent {
                HStack(spacing: AppSpacing.sm) {
                    Text(entry.formattedAmount)
                        .font(.system(.headline, design: .rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(.primary)
                    Image(systemName: "chevron.forward").font(.footnote.bold()).foregroundStyle(.tertiary)
                }
            } label: {
                if inline {
                    Image(systemName: "creditcard.fill")
                        .foregroundStyle(LinearGradient(diagonal: viewModel.accentColors.billingChart.chartGradient))
                        .accessibilityLabel("最新の請求")
                } else {
                    SectionHeader(title: "最新の請求", systemImage: "creditcard.fill",
                                  gradientColors: viewModel.accentColors.billingChart.chartGradient)
                }
            }
            .padding(.horizontal, inline ? AppSpacing.md : AppSpacing.xl)
            .padding(.vertical, compact ? AppSpacing.sm : AppSpacing.lg)
            .frame(minHeight: 44)
            .cardSurface()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("請求タブを開きます")
    }
}

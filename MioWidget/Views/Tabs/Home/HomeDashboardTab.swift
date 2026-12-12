import SwiftUI

struct HomeDashboardTab: View {
    @Bindable var viewModel: AppViewModel
    let presentOnboarding: () -> Void
    let showBilling: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var sizeClass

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
        let single = visible.count == 1
        let compact = single && (size.height < 600 || dynamicTypeSize >= .xxLarge)
        let gap = compact ? AppSpacing.sm : single ? AppSpacing.md : AppSpacing.lg
        let split = single && size.width >= 560 && size.height < 490 && !dynamicTypeSize.isAccessibilitySize
        let layout = split ? AnyLayout(HStackLayout(alignment: .top, spacing: gap))
                           : AnyLayout(VStackLayout(spacing: gap))
        return ScrollView {
            layout {
                VStack(spacing: gap) {
                    lineHeader(lines, fetchedAt: payload.fetchedAt)
                    lineCards(visible, in: lines, compact: compact)
                    if let latest = payload.bill.latestEntry {
                        billShortcut(latest, compact: compact)
                    }
                }
                .frame(width: split ? size.width * 0.43 : nil)
                .fixedSize(horizontal: false, vertical: true)

                UsageChartSwitcher(monthly: preferences.homeLines(from: payload.monthlyUsage),
                                   daily: preferences.homeLines(from: payload.dailyUsageWithHistory),
                                   accentColors: viewModel.accentColors, alerts: viewModel.usageAlertSettings,
                                   selection: $viewModel.displayPreferences.defaultUsageChart,
                                   compact: compact,
                                   arrangement: chartArrangement(in: size, single: single, split: split))
                    .padding(.top, single ? 0 : AppSpacing.sm)
            }
            .padding(.horizontal, sizeClass == .regular ? AppSpacing.xxl : AppSpacing.lg)
            .padding(.vertical, gap)
            // 1枚なら残りの高さをグラフに割り当て、文字拡大などで足りないときだけスクロール。
            .frame(idealHeight: single ? size.height : nil, alignment: .top)
        }
        .refreshable { await viewModel.refresh() }
    }

    private func chartArrangement(in size: CGSize, single: Bool, split: Bool) -> UsageChartSwitcher.Arrangement {
        guard sizeClass == .regular, !split else { return .picker }
        if size.width >= 760 && size.width > size.height { return .sideBySide }
        return !single || size.height >= 820 ? .stacked : .picker
    }

    private func lineHeader(_ lines: [TrafficSummary.ServiceInfo], fetchedAt: Date) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: AppSpacing.sm))
            : AnyLayout(HStackLayout(spacing: AppSpacing.sm))
        return layout {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text("登録回線").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Text("\(fetchedAt, format: .dateTime.month().day().hour().minute()) 更新")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if lines.count > 1 { linePicker(lines) }
        }
        .padding(.horizontal, AppSpacing.xs)
    }

    private func lineCards(_ visible: [TrafficSummary.ServiceInfo], in lines: [TrafficSummary.ServiceInfo],
                           compact: Bool) -> some View {
        let useGrid = sizeClass == .regular && visible.count > 1 && !dynamicTypeSize.isAccessibilitySize
        let column = GridItem(useGrid ? .adaptive(minimum: 340) : .flexible(), spacing: AppSpacing.md)
        return LazyVGrid(columns: [column], spacing: AppSpacing.md) {
            ForEach(visible) { info in
                let index = lines.firstIndex { $0.id == info.id } ?? 0
                ServiceInfoCard(info: info, lineNumber: index + 1, accentColors: viewModel.accentColors,
                                hidePhoneOnScreenshot: viewModel.displayPreferences.hidePhoneOnScreenshot,
                                compact: compact)
            }
        }
    }

    private func linePicker(_ lines: [TrafficSummary.ServiceInfo]) -> some View {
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
                Text(title)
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
        .accessibilityValue(Text(title))
    }

    private func billShortcut(_ entry: BillSummaryResponse.BillEntry, compact: Bool) -> some View {
        Button(action: showBilling) {
            LabeledContent {
                HStack(spacing: AppSpacing.sm) {
                    Text(entry.formattedAmount)
                        .font(.system(.headline, design: .rounded)).monospacedDigit()
                        .foregroundStyle(.primary)
                    Image(systemName: "chevron.forward").font(.footnote.bold()).foregroundStyle(.tertiary)
                }
            } label: {
                SectionHeader(title: "最新の請求", systemImage: "creditcard.fill",
                              gradientColors: viewModel.accentColors.billingChart.chartGradient)
            }
            .padding(.horizontal, AppSpacing.xl)
            .padding(.vertical, compact ? AppSpacing.sm : AppSpacing.lg)
            .frame(minHeight: 44)
            .cardSurface()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("請求タブを開きます")
    }
}

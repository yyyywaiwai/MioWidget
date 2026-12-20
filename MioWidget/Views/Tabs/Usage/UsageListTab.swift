import SwiftUI

struct UsageListTab: View {
    let viewModel: AppViewModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selection: UsageChartDefault = .monthly
    @State private var isStatusExpanded = false

    var body: some View {
        Group {
            if sizeClass == .regular && !dynamicTypeSize.isAccessibilitySize {
                page {
                    HStack(alignment: .top, spacing: AppSpacing.xxl) {
                        ForEach(UsageChartDefault.allCases, id: \.self) { period in
                            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                                SectionHeader(title: "\(period.label)利用量", systemImage: period.systemImage,
                                              gradientColors: viewModel.accentColors[period].chartGradient)
                                content(for: period)
                            }
                            .frame(maxWidth: .infinity, alignment: .top)
                        }
                    }
                }
            } else {
                VStack(spacing: 0) {
                    UsagePeriodSelector(selection: $selection, accentColors: viewModel.accentColors)
                        .padding([.horizontal, .top], AppSpacing.lg)
                    TabView(selection: $selection) {
                        ForEach(UsageChartDefault.allCases, id: \.self) { period in
                            page { content(for: period) }.tag(period)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DashboardBackground())
    }

    private func page<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(spacing: sizeClass == .regular ? AppSpacing.xxl : AppSpacing.xl) {
                content()
                ServiceStatusSection(status: viewModel.payload?.serviceStatus, isExpanded: $isStatusExpanded)
            }
            .padding(sizeClass == .regular ? AppSpacing.xxl : AppSpacing.lg)
        }
        .refreshable { await viewModel.refresh() }
    }

    @ViewBuilder private func content(for period: UsageChartDefault) -> some View {
        let payload = viewModel.payload
        switch period {
        case .monthly: services(payload?.monthlyUsage ?? [], for: period)
        case .daily:
            if let payload {
                historyButton(hasHistory: payload.thirtyDayUsage?.isEmpty == false)
            }
            services(payload?.dailyUsageWithHistory ?? [], for: period)
        }
    }

    @ViewBuilder private func historyButton(hasHistory: Bool) -> some View {
        let loading = viewModel.state.isLoadingHistory
        let label = HStack(spacing: AppSpacing.md) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(loading ? "30日表を取得中…" : hasHistory ? "30日表を更新" : "30日表を取得")
                    .font(.headline).foregroundStyle(.tint)
                Text("会員サイトから手動で取得します。")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if loading {
                ProgressView()
            } else {
                Image(systemName: hasHistory ? "arrow.clockwise" : "arrow.down.circle")
                    .font(.title2).foregroundStyle(.tint).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, AppSpacing.xl)
        .padding(.vertical, AppSpacing.lg)
        .cardSurface()
        .contentShape(Rectangle())

        if loading {
            label.accessibilityElement(children: .combine)
        } else {
            Button {
                Task { await viewModel.refresh(.history) }
            } label: {
                label
            }
            .buttonStyle(.plain)
            .disabled(viewModel.state.isLoading)
        }
    }

    @ViewBuilder private func services<Entry>(_ lines: [UsageService<Entry>], for period: UsageChartDefault) -> some View {
        if lines.isEmpty {
            let unit = period == .monthly ? "月" : "日"
            EmptyStateView(
                title: "\(period.label)データがありません",
                message: "最新の利用量を取得すると、ここに\(unit)ごとの通信量が表示されます。",
                systemImage: period == .monthly ? "calendar.badge.clock" : "clock.badge.questionmark"
            ) {
                Button("最新取得", action: viewModel.refreshManually).buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity)
        } else {
            // 同じ期間内では回線をまたいで棒の縮尺をそろえる。
            let preferences = viewModel.displayPreferences
            let registeredLines = viewModel.payload?.top.serviceInfoList ?? []
            let maximum = lines.lazy.flatMap(\.entries).compactMap {
                $0.displayedAmount(showsLowSpeed: preferences.showsLowSpeedUsage)
            }.max() ?? 0
            LazyVStack(alignment: .leading, spacing: AppSpacing.lg) {
                ForEach(lines) { service in
                    let index = registeredLines.firstIndex { $0.id == service.id }
                    UsageServiceCard(service: service, line: index.map { registeredLines[$0] },
                                     lineNumber: index.map { $0 + 1 }, period: period, maximum: maximum,
                                     accentColors: viewModel.accentColors, alerts: viewModel.usageAlertSettings,
                                     preferences: preferences)
                }
            }
        }
    }
}

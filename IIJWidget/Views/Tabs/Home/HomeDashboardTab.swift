import SwiftUI

struct HomeDashboardTab: View {
    @Bindable var viewModel: AppViewModel
    let presentOnboarding: () -> Void

    var body: some View {
        let colors = viewModel.accentColors
        Group {
            if let payload = viewModel.payload {
                let latest = payload.bill.latestEntry?.plainAmountText
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: AppSpacing.xl) {
                        SectionHeader(title: "登録回線一覧", systemImage: "antenna.radiowaves.left.and.right",
                                      gradientColors: colors.monthlyChart.chartGradient)
                        LazyVStack(spacing: AppSpacing.lg) {
                            ForEach(payload.top.serviceInfoList) { info in
                                ServiceInfoCard(info: info, latestBillAmount: latest, accentColors: colors,
                                                hidePhoneOnScreenshot: viewModel.displayPreferences.hidePhoneOnScreenshot)
                            }
                        }
                        UsageChartSwitcher(monthly: payload.monthlyUsage, daily: payload.dailyUsageWithHistory,
                                           accentColors: colors, alerts: viewModel.usageAlertSettings,
                                           selection: $viewModel.displayPreferences.defaultUsageChart)
                    }
                    .padding(AppSpacing.lg)
                }
                .refreshable { await viewModel.refresh() }
            } else {
                EmptyStateView(title: "ダッシュボードがありません",
                               message: "ログイン情報を設定して最新の残量を取得すると、ここに表示されます。",
                               systemImage: "antenna.radiowaves.left.and.right.slash") {
                    Button("ログイン情報を設定", action: presentOnboarding).buttonStyle(.borderedProminent)
                    Button("最新取得", action: viewModel.refreshManually)
                }
            }
        }
        .background(Color(.systemGroupedBackground))
    }
}

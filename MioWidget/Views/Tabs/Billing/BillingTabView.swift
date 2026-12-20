import SwiftUI

struct BillingTabView: View {
    @Bindable var viewModel: AppViewModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var presentedEntry: BillSummaryResponse.BillEntry?
    @State private var waitingForWebBilling = false

    var body: some View {
        let bill = viewModel.usesWebBilling ? viewModel.webBill : viewModel.payload?.bill
        GeometryReader { geometry in
            let wide = sizeClass == .regular && geometry.size.width >= 860 && !dynamicTypeSize.isAccessibilitySize
            ScrollView {
                VStack(spacing: AppSpacing.xl) {
                    CapsuleSegmentSelector(
                        segments: [
                            .init(value: false, title: "通常", systemImage: "banknote",
                                  gradient: viewModel.accentColors.billingChart.chartGradient),
                            .init(value: true, title: "会員サイト（長期）", systemImage: "globe",
                                  gradient: viewModel.accentColors.billingChart.chartGradient)
                        ],
                        selection: $viewModel.usesWebBilling
                    )
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("請求の取得先")
                    .disabled(waitingForWebBilling || viewModel.state.isLoading || !viewModel.hasStoredCredentials)
                    .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : 480)
                    .onChange(of: viewModel.usesWebBilling) {
                        if viewModel.usesWebBilling, viewModel.webBill == nil {
                            // 先に始まった自動更新を待つ間も、空の請求履歴とは区別する。
                            waitingForWebBilling = true
                            Task {
                                defer { waitingForWebBilling = false }
                                await viewModel.refresh(.webBilling)
                            }
                        }
                    }
                    if let bill, let latest = bill.latestEntry {
                        billingContent(bill, latest: latest, wide: wide)
                    } else if viewModel.usesWebBilling && (waitingForWebBilling || viewModel.state.isLoadingWebBilling) {
                        ProgressView("会員サイトから請求履歴を取得中…").padding(.top, AppSpacing.xxl)
                    } else {
                        EmptyStateView(
                            title: "請求データがありません",
                            message: viewModel.usesWebBilling
                                ? "会員サイトの請求履歴を取得します。下に引っ張るか、「最新取得」をタップしてください。"
                                : "下に引っ張るか、「最新取得」をタップしてください。",
                            systemImage: "yensign.circle"
                        ) {
                            Button("最新取得") { Task { await viewModel.refresh(viewModel.billingRequest) } }
                                .buttonStyle(.borderedProminent)
                                .disabled(viewModel.state.isLoading || !viewModel.canSubmit)
                        }
                    }
                }
                .padding(sizeClass == .regular ? AppSpacing.xxl : AppSpacing.lg)
            }
            .refreshable { await viewModel.refresh(viewModel.billingRequest) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DashboardBackground())
        }
        .sheet(item: $presentedEntry) { entry in
            if let bill {
                BillDetailSheet(viewModel: viewModel, entries: bill.billList, selected: entry)
                    .presentationDetents([.large, .medium]).presentationDragIndicator(.visible)
            }
        }
    }

    private func billingContent(_ bill: BillSummaryResponse, latest: BillSummaryResponse.BillEntry, wide: Bool) -> some View {
        let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: AppSpacing.xl))
                          : AnyLayout(VStackLayout(spacing: AppSpacing.xl))
        let palette = viewModel.accentColors.billingChart
        return layout {
            VStack(spacing: AppSpacing.xl) {
                BillingHighlightCard(entry: latest, gradientColors: palette.chartGradient) { presentedEntry = $0 }
                if viewModel.displayPreferences.showsBillingChart {
                    BillingBarChart(bill: bill, palette: palette)
                }
            }
            .frame(maxWidth: .infinity)
            BillSummaryList(bill: bill) { presentedEntry = $0 }
                .frame(maxWidth: wide ? 400 : nil)
        }
    }
}

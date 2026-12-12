import SwiftUI

struct BillingTabView: View {
    let viewModel: AppViewModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var presentedEntry: BillSummaryResponse.BillEntry?

    var body: some View {
        let bill = viewModel.payload?.bill
        GeometryReader { geometry in
            let wide = sizeClass == .regular && geometry.size.width > geometry.size.height
            let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: AppSpacing.xl))
                              : AnyLayout(VStackLayout(spacing: AppSpacing.xl))
            ScrollView {
                layout {
                    if let bill {
                        let palette = viewModel.accentColors.billingChart
                        VStack(spacing: AppSpacing.xl) {
                            BillingHighlightCard(entry: bill.latestEntry, accent: palette.previewSymbolColor) {
                                presentedEntry = $0
                            }
                            if viewModel.displayPreferences.showsBillingChart {
                                BillingBarChart(bill: bill, palette: palette)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        BillSummaryList(bill: bill, accent: palette.previewSymbolColor) { presentedEntry = $0 }
                            .padding(AppSpacing.lg).cardSurface(cornerRadius: AppRadius.lg)
                            .frame(maxWidth: wide ? 400 : nil)
                    } else {
                        EmptyStateView(
                            title: "請求データがありません",
                            message: "請求データがまだ取得されていません。下に引っ張るか、「最新取得」をタップしてください。",
                            systemImage: "yensign.circle"
                        ) {
                            Button("最新取得", action: viewModel.refreshManually).buttonStyle(.borderedProminent)
                        }
                    }
                }
                .padding(AppSpacing.lg)
            }
            .refreshable { await viewModel.refresh() }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemGroupedBackground))
        }
        .sheet(item: $presentedEntry) { entry in
            if let bill {
                BillDetailSheet(viewModel: viewModel, entries: bill.billList, selected: entry)
                    .presentationDetents([.large, .medium]).presentationDragIndicator(.visible)
            }
        }
    }
}

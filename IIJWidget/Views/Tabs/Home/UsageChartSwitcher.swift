import SwiftUI

struct UsageChartSwitcher: View {
    let monthly: [MonthlyUsageService]
    let daily: [DailyUsageService]
    let accentColors: AccentColorSettings
    let alerts: UsageAlertSettings
    @Binding var selection: UsageChartDefault
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var wide = false

    var body: some View {
        if sizeClass == .regular {
            let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: AppSpacing.lg))
                              : AnyLayout(VStackLayout(spacing: AppSpacing.lg))
            layout {
                ForEach(UsageChartDefault.allCases, id: \.self) { card($0) }
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: Bool.self, of: { $0.size.width > 900 }) { wide = $0 }
        } else {
            VStack(spacing: AppSpacing.lg) {
                UsagePeriodSelector(selection: $selection, accentColors: accentColors)
                ZStack {
                    card(selection).id(selection)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .move(edge: selection == .monthly ? .leading : .trailing)),
                            removal: .opacity.combined(with: .move(edge: selection == .monthly ? .trailing : .leading))))
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: selection)
            }
        }
    }

    @ViewBuilder private func card(_ period: UsageChartDefault) -> some View {
        switch period {
        case .monthly:
            UsageChartCard(period: period, services: monthly, points: monthlyChartPoints,
                           accentColors: accentColors, alerts: alerts)
        case .daily:
            UsageChartCard(period: period, services: daily, points: dailyChartPoints,
                           accentColors: accentColors, alerts: alerts)
        }
    }
}

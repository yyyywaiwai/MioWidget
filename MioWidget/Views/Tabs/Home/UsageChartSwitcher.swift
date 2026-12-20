import SwiftUI

struct UsageChartSwitcher: View {
    enum Arrangement { case picker, condensedPicker, stacked, sideBySide }

    let monthly: [MonthlyUsageService]
    let daily: [DailyUsageService]
    let accentColors: AccentColorSettings
    let alerts: UsageAlertSettings
    @Binding var selection: UsageChartDefault
    let compact: Bool
    let arrangement: Arrangement
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        switch arrangement {
        case .stacked, .sideBySide:
            let layout = arrangement == .sideBySide
                ? AnyLayout(HStackLayout(alignment: .top, spacing: AppSpacing.lg))
                : AnyLayout(VStackLayout(spacing: AppSpacing.lg))
            layout {
                ForEach(UsageChartDefault.allCases, id: \.self) { card($0) }
            }
            .frame(maxWidth: .infinity)
        case .picker, .condensedPicker:
            let spacing = arrangement == .condensedPicker ? AppSpacing.xs : (compact ? AppSpacing.sm : AppSpacing.lg)
            VStack(spacing: spacing) {
                UsagePeriodSelector(selection: $selection, accentColors: accentColors)
                card(selection).id(selection)
                    .transition(.opacity)
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: selection)
        }
    }

    @ViewBuilder private func card(_ period: UsageChartDefault) -> some View {
        switch period {
        case .monthly:
            UsageChartCard(period: period, services: monthly, points: monthlyChartPoints,
                           accentColors: accentColors, warningIDs: period.warningIDs(in: monthly, settings: alerts),
                           compact: compact, showsHeading: arrangement != .condensedPicker)
        case .daily:
            UsageChartCard(period: period, services: daily, points: dailyChartPoints,
                           accentColors: accentColors, warningIDs: period.warningIDs(in: daily, settings: alerts),
                           compact: compact, showsHeading: arrangement != .condensedPicker)
        }
    }
}

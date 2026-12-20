import SwiftUI

struct UsagePeriodSelector: View {
    @Binding var selection: UsageChartDefault
    let accentColors: AccentColorSettings

    var body: some View {
        CapsuleSegmentSelector(
            segments: UsageChartDefault.allCases.map { period in
                .init(value: period, title: period.label, systemImage: period.systemImage,
                      gradient: accentColors[period].chartGradient)
            },
            selection: $selection
        )
    }
}

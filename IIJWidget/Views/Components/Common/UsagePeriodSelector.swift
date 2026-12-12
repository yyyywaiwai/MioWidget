import SwiftUI

struct UsagePeriodSelector: View {
    @Binding var selection: UsageChartDefault
    let accentColors: AccentColorSettings
    @Namespace private var indicator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 0) {
            ForEach(UsageChartDefault.allCases, id: \.self) { period in
                let selected = period == selection
                Button {
                    selection = period
                } label: {
                    HStack(spacing: AppSpacing.sm) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            Image(systemName: period.systemImage)
                                .foregroundStyle(LinearGradient(diagonal: selected
                                    ? accentColors[period].chartGradient : [.secondary, .secondary]))
                        }
                        Text(period.label)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(selected ? .primary : .secondary)
                    .padding(.vertical, AppSpacing.sm)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Capsule())
                    .background {
                        if selected {
                            Color.clear.dashboardControl()
                                .matchedGeometryEffect(id: "selectedSegment", in: indicator)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(period.label)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(AppSpacing.xs)
        .background(.primary.opacity(0.065), in: Capsule())
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

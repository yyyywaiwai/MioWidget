import SwiftUI

struct ServiceInfoCard: View {
    let info: TrafficSummary.ServiceInfo
    let lineNumber: Int
    let accentColors: AccentColorSettings
    let hidePhoneOnScreenshot: Bool
    let compact: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: AppSpacing.lg))
                             : AnyLayout(HStackLayout(spacing: AppSpacing.md))
        layout {
            VStack(alignment: .leading, spacing: compact ? AppSpacing.xs : AppSpacing.sm) {
                ServiceLineHeader(number: lineNumber, phone: info.phoneNo, hidePhoneOnScreenshot: hidePhoneOnScreenshot,
                                  colors: accentColors.monthlyChart.chartGradient)
                remaining
                Text(info.planSummary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let remaining = info.remainingDataGB, let total = info.totalCapacity, total > 0 {
                let ratio = max(0, remaining / total)
                ServiceUsageRing(ratio: ratio, colors: accentColors.widgetRingColors(for: ratio))
            }
        }
        .padding(.horizontal, compact ? AppSpacing.md : AppSpacing.xl)
        .padding(.vertical, compact ? AppSpacing.sm : AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    @ViewBuilder private var remaining: some View {
        if let value = info.remainingDataGB {
            let amount = value.formatted(.number.precision(.fractionLength(2)))
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                if (info.totalCapacity ?? 0) <= 0 {
                    Text("残り").font(.subheadline).foregroundStyle(.secondary)
                }
                Text(amount)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .contentTransition(.numericText(value: value))
                Text("GB").font(.system(.headline, design: .rounded)).foregroundStyle(.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.65).monospacedDigit()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("データ残量")
            .accessibilityValue("\(amount)ギガバイト")
        } else {
            Text("残量未取得").font(.headline).foregroundStyle(.secondary)
        }
    }
}

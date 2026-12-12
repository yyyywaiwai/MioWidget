import SwiftUI

struct ServiceInfoCard: View {
    let info: TrafficSummary.ServiceInfo
    let latestBillAmount: String?
    let accentColors: AccentColorSettings
    let hidePhoneOnScreenshot: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title) private var ringSize: CGFloat = 120

    private var ratio: Double {
        guard let remaining = info.remainingDataGB, let total = info.totalCapacity, total > 0 else { return 0 }
        return min(max(remaining / total, 0), 1)
    }

    var body: some View {
        let vertical = dynamicTypeSize.isAccessibilitySize
        let layout = vertical ? AnyLayout(VStackLayout(alignment: .leading, spacing: AppSpacing.lg))
                              : AnyLayout(HStackLayout(spacing: AppSpacing.xl))
        let colors = accentColors.widgetRingColors(for: ratio)
        layout {
            details(colors: colors)
            if !vertical { Spacer(minLength: AppSpacing.md) }
            if let remaining = info.remainingDataGB, let total = info.totalCapacity, total > 0 {
                ServiceUsageRing(remainingGB: remaining, totalCapacityGB: total, ratio: ratio,
                                 colors: colors, size: min(ringSize, 176))
            }
        }
        .padding(AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private func details(colors: [Color]) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm + 2) {
            Text(info.displayPlanName).font(.system(.headline, design: .rounded, weight: .bold))
                .serviceIcon("simcard.fill", size: 14, color: LinearGradient(diagonal: colors), heading: true)
            VStack(alignment: .leading, spacing: AppSpacing.xs + 2) {
                ScreenshotProtectedText(text: info.phoneLabel, foregroundStyle: .secondary, isProtected: hidePhoneOnScreenshot)
                    .serviceIcon("phone.fill")
                if let total = info.totalCapacity {
                    Text("プラン容量 \(total, specifier: "%.0f")GB").font(.system(.caption, design: .rounded))
                        .foregroundStyle(.secondary).serviceIcon("externaldrive.fill")
                }
            }
            if let remaining = info.remainingDataGB {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Text("\(remaining, specifier: "%.2f")")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .contentTransition(.numericText(value: remaining))
                    Text("GB").font(.system(.subheadline, design: .rounded, weight: .semibold)).foregroundStyle(.secondary)
                    Text("残").font(.system(.caption, design: .rounded)).foregroundStyle(.secondary)
                }
                .monospacedDigit()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("データ残量")
                .accessibilityValue("\(String(format: "%.2f", remaining))ギガバイト")
            }
            if let latestBillAmount {
                Text(latestBillAmount).font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .serviceIcon("yensign.circle.fill", size: 12, color: accentColors.billingChart.previewSymbolColor)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("直近のご請求")
            }
        }
    }
}

extension View {
    func serviceIcon(_ symbol: String, size: CGFloat = 10, color: some ShapeStyle = .secondary,
                     heading: Bool = false) -> some View {
        HStack(spacing: heading ? AppSpacing.sm : AppSpacing.xs + 2) {
            Image(systemName: symbol).font(.system(size: size, weight: heading ? .medium : .regular))
                .foregroundStyle(color).accessibilityHidden(true)
            self
        }
    }
}

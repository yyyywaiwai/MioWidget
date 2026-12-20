import SwiftUI

struct ServiceInfoCard: View {
    let info: TrafficSummary.ServiceInfo
    let lineNumber: Int
    let accentColors: AccentColorSettings
    let hidePhoneOnScreenshot: Bool
    let compact: Bool
    let pendingHighSpeed: Bool?
    let setHighSpeed: (Bool) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: AppSpacing.lg))
                             : AnyLayout(HStackLayout(spacing: AppSpacing.sm))
        return VStack(alignment: .leading, spacing: stacked ? AppSpacing.sm : 0) {
            if stacked {
                highSpeedControl.frame(maxWidth: .infinity, alignment: .trailing)
            }
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                ServiceLineHeader(number: lineNumber, phone: info.phoneNo, hidePhoneOnScreenshot: hidePhoneOnScreenshot,
                                  colors: accentColors.monthlyChart.chartGradient)
                    .padding(.vertical, AppSpacing.sm)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                if !stacked { highSpeedControl }
            }

            layout {
                VStack(alignment: .leading, spacing: compact ? AppSpacing.xs : AppSpacing.sm) {
                    remaining
                        .fixedSize(horizontal: false, vertical: true)
                    Text(info.planSummary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(stacked ? nil : 1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let remaining = info.remainingDataGB, let total = info.totalCapacity, total > 0 {
                    let ratio = max(0, remaining / total)
                    ServiceUsageRing(ratio: ratio, colors: accentColors.widgetRingColors(for: ratio),
                                     compact: compact && !stacked)
                }
            }
        }
        .padding(.horizontal, compact ? AppSpacing.md : AppSpacing.lg)
        .padding(.top, compact && !stacked ? 0 : AppSpacing.xs)
        .padding(.bottom, compact ? AppSpacing.md : AppSpacing.lg)
        .cardSurface()
    }

    @ViewBuilder private var highSpeedControl: some View {
        if let enabled = info.highSpeedEnabled {
            let stacked = dynamicTypeSize.isAccessibilitySize
            HStack(spacing: AppSpacing.xs) {
                HStack(spacing: AppSpacing.xs) {
                    Text(pendingHighSpeed == nil ? "高速通信" : "切替中")
                        .font(stacked ? .subheadline : .caption2.weight(.semibold))
                    if pendingHighSpeed != nil {
                        ProgressView().controlSize(.mini)
                    }
                }
                .frame(minWidth: 52, alignment: .trailing)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
                Toggle("高速通信", isOn: Binding(get: { pendingHighSpeed ?? enabled }, set: setHighSpeed))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .scaleEffect(stacked ? 1 : 0.65, anchor: .trailing)
                    .frame(width: stacked ? nil : 44, height: 44, alignment: .trailing)
                    // 縮小した標準スイッチが拾わない余白のタップだけを受け取る。
                    .background {
                        Button { setHighSpeed(!enabled) } label: {
                            Color.clear.contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHidden(true)
                    }
                    .accessibilityLabel(pendingHighSpeed == nil ? "回線\(lineNumber)の高速通信" : "回線\(lineNumber)の高速通信を切り替え中")
            }
            .fixedSize(horizontal: !stacked, vertical: true)
        } else {
            Text("高速通信 未取得")
                .font(.caption2).foregroundStyle(.secondary)
                .frame(minHeight: 44)
                .accessibilityLabel("回線\(lineNumber)の高速通信の状態は未取得です")
        }
    }

    @ViewBuilder private var remaining: some View {
        if let value = info.remainingDataGB {
            let amount = value.formatted(.number.precision(.fractionLength(2)))
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                if (info.totalCapacity ?? 0) <= 0 {
                    Text("残り").font(.subheadline).foregroundStyle(.secondary)
                }
                Text(amount)
                    .font(.system(compact ? .title : .largeTitle, design: .rounded, weight: .bold))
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

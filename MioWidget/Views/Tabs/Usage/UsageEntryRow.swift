import SwiftUI

struct UsageEntryRow<Entry: UsageEntry>: View {
    let entry: Entry
    let showsLowSpeed: Bool
    let maximum: Double
    let palette: AccentPalette
    let exceedsThreshold: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let amount = entry.displayedAmount(showsLowSpeed: showsLowSpeed)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: AppSpacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: AppSpacing.sm))

        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            layout {
                Text(entry.id)
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    if exceedsThreshold {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(LinearGradient(diagonal: palette.chartGradient))
                    }
                    if let amount {
                        Text(number(amount)).font(.system(.headline, design: .rounded))
                        Text(entry.unit).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    } else {
                        Text(entry.hasData ? "—" : entry.note ?? "データなし")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            if let amount {
                comparisonBar(amount)
                if showsLowSpeed {
                    layout {
                        Text("高速 \(volume(entry.highSpeed))")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("低速 \(volume(entry.lowSpeed))")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.id)
        .accessibilityValue(accessibilityText)
    }

    private func comparisonBar(_ amount: Double) -> some View {
        Capsule()
            .fill(.quaternary)
            .overlay {
                if amount > 0 && maximum > 0 {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(LinearGradient(colors: palette.chartGradient, startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(proxy.size.height, proxy.size.width * amount / maximum))
                    }
                }
            }
            .frame(height: 5)
    }

    private func number(_ value: Double) -> String {
        if value > 0 && value < 0.01 { return "<0.01" }
        return value.formatted(.number.precision(.fractionLength(entry.unit == "GB" ? 2...2 : 0...2)))
    }

    private func volume(_ value: Double?) -> String {
        value.map { "\(number($0)) \(entry.unit)" } ?? "—"
    }

    private var accessibilityText: String {
        guard entry.hasData else { return entry.note ?? "データなし" }
        var parts = ["高速 \(volume(entry.highSpeed))"]
        if showsLowSpeed {
            if let total = entry.displayedAmount(showsLowSpeed: true) {
                parts.insert("合計 \(volume(total))", at: 0)
            }
            parts.append("低速 \(volume(entry.lowSpeed))")
        }
        if exceedsThreshold { parts.append("高速と低速の合計が使いすぎアラートのしきい値を超えています") }
        return parts.joined(separator: "、")
    }
}

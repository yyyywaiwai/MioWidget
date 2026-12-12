import SwiftUI

struct UsageEntryRow<Entry: UsageEntry>: View {
    let entry: Entry
    let showsLowSpeed: Bool
    let warningColor: Color?

    var body: some View {
        HStack(spacing: AppSpacing.sm) {
            Text(entry.id).font(.system(.callout, design: .rounded)).monospacedDigit()
                .foregroundStyle(.secondary)
            Spacer(minLength: AppSpacing.sm)
            if entry.hasData {
                if let warningColor {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(warningColor).accessibilityHidden(true)
                }
                if showsLowSpeed {
                    VStack(alignment: .trailing, spacing: 2) {
                        speed("bolt.fill", entry.highSpeedText)
                        speed("tortoise.fill", entry.lowSpeedText)
                    }
                    .font(.system(.caption, design: .rounded, weight: .medium))
                    .monospacedDigit().foregroundStyle(warningColor ?? .secondary)
                } else {
                    Text(entry.highSpeedText ?? "-")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .monospacedDigit().foregroundStyle(warningColor ?? .primary)
                }
            } else if let note = entry.note {
                Text(note).font(.system(.caption, design: .rounded)).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, AppSpacing.sm + 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.id)
        .accessibilityValue(accessibilityText)
    }

    private func speed(_ symbol: String, _ text: String?) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: symbol).font(.system(size: 9))
            Text(text ?? "-")
        }
    }

    private var accessibilityText: String {
        guard entry.hasData else { return entry.note ?? "データなし" }
        var parts = ["高速 \(entry.highSpeedText ?? "-")"]
        if showsLowSpeed { parts.append("低速 \(entry.lowSpeedText ?? "-")") }
        if warningColor != nil { parts.append("使いすぎアラートのしきい値を超えています") }
        return parts.joined(separator: "、")
    }
}

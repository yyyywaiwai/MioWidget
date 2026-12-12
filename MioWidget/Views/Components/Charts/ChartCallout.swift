import SwiftUI

struct ChartCallout: View {
    let title: String
    let valueText: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Text(valueText).font(.system(.subheadline, design: .rounded, weight: .bold))
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: .rect(cornerRadius: AppRadius.sm))
        .shadow(color: .black.opacity(0.09), radius: 4, y: 2)
        .accessibilityElement(children: .combine)
        .allowsHitTesting(false)
    }
}

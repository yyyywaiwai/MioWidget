import SwiftUI

struct DashboardCard: ViewModifier {
    let title: String
    let subtitle: String
    var compact = false
    var showsHeading = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: compact ? AppSpacing.sm : AppSpacing.lg) {
            if showsHeading {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: AppSpacing.xs) { headings }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) { headings }
                }
            }
            content
        }
        .padding(compact ? AppSpacing.md : AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    @ViewBuilder private var headings: some View {
        Text(title)
            .font(.headline.bold())
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
        if !subtitle.isEmpty {
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

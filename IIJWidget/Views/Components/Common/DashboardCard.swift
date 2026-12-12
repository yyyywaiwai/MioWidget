import SwiftUI

struct DashboardCard<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(title).font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary).accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle).font(.system(.caption, design: .rounded)).foregroundStyle(.secondary)
                }
            }
            content()
        }
        .padding(AppSpacing.xl).frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}

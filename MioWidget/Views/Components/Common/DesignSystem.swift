import SwiftUI

enum AppSpacing {
    static let xs: CGFloat = 4, sm: CGFloat = 8, md: CGFloat = 12
    static let lg: CGFloat = 16, xl: CGFloat = 20, xxl: CGFloat = 24
}

enum AppRadius {
    static let sm: CGFloat = 12, md: CGFloat = 16, lg: CGFloat = 20, xl: CGFloat = 24
}

enum CardElevation { case flat, raised }

extension LinearGradient {
    init(diagonal colors: [Color]) {
        self.init(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct DashboardBackground: View {
    var body: some View {
        LinearGradient(colors: [.accentColor.opacity(0.075), .clear, .clear],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .background(Color(.systemGroupedBackground))
            .ignoresSafeArea()
    }
}

extension View {
    func cardSurface(cornerRadius: CGFloat = AppRadius.xl, elevation: CardElevation = .raised) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background {
            shape.fill(Color(.secondarySystemGroupedBackground))
                .shadow(color: elevation == .raised ? .black.opacity(0.035) : .clear, radius: 8, y: 3)
        }
    }

    // 数値やグラフは不透明な面に載せ、操作部分だけをガラスにする。
    @ViewBuilder func dashboardControl(fallback: Color = Color(.secondarySystemGroupedBackground)) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(), in: .capsule)
        } else {
            background(fallback, in: Capsule())
        }
    }
}

struct SectionHeader: View {
    let title, systemImage: String
    let gradientColors: [Color]

    var body: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: systemImage)
                .foregroundStyle(LinearGradient(diagonal: gradientColors))
                .accessibilityHidden(true)
            Text(title)
        }
        .font(.system(.headline, design: .rounded, weight: .bold))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

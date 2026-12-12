import SwiftUI

enum AppSpacing {
    static let xs: CGFloat = 4, sm: CGFloat = 8, md: CGFloat = 12
    static let lg: CGFloat = 16, xl: CGFloat = 20, xxl: CGFloat = 24
}

enum AppRadius {
    static let sm: CGFloat = 12, md: CGFloat = 16, lg: CGFloat = 20, xl: CGFloat = 24
}

enum CardStroke { case neutral, tinted([Color]) }
enum CardElevation { case flat, raised }

extension LinearGradient {
    init(diagonal colors: [Color]) {
        self.init(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension View {
    func cardSurface(cornerRadius: CGFloat = AppRadius.xl, material: Material = .thinMaterial,
                     stroke: CardStroke = .neutral, elevation: CardElevation = .raised) -> some View {
        background(CardSurface(radius: cornerRadius, material: material, stroke: stroke, raised: elevation == .raised))
    }
}

private struct CardSurface: View {
    let radius: CGFloat
    let material: Material
    let stroke: CardStroke
    let raised: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let colors: [Color] = switch stroke {
        case .neutral: [.white.opacity(dark ? 0.12 : 0.5), .white.opacity(dark ? 0.04 : 0.15)]
        case .tinted(let tint): [tint.first?.opacity(0.3) ?? .clear, tint.last?.opacity(0.1) ?? .clear]
        }
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(material)
            .overlay { shape.stroke(LinearGradient(diagonal: colors), lineWidth: 1) }
            .shadow(color: raised ? .black.opacity(dark ? 0.25 : 0.05) : .clear,
                    radius: raised ? 12 : 0, y: raised ? 6 : 0)
    }
}

struct UsagePeriodSelector: View {
    @Binding var selection: UsageChartDefault
    let accentColors: AccentColorSettings
    @Namespace private var indicator

    var body: some View {
        HStack(spacing: 0) {
            ForEach(UsageChartDefault.allCases, id: \.self) { period in
                let selected = period == selection
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { selection = period }
                } label: {
                    HStack(spacing: AppSpacing.sm) {
                        Image(systemName: period.systemImage).font(.system(size: 14, weight: .semibold))
                        Text(period.label).font(.system(.subheadline, design: .rounded, weight: .bold))
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(selected ? Color.white : Color.secondary)
                    .padding(.horizontal, AppSpacing.lg).padding(.vertical, AppSpacing.md)
                    .frame(maxWidth: .infinity).contentShape(Capsule())
                    .background {
                        if selected {
                            let colors = accentColors[period].chartGradient
                            Capsule().fill(LinearGradient(diagonal: colors))
                                .shadow(color: colors.first?.opacity(0.4) ?? .clear, radius: 8, y: 4)
                                .matchedGeometryEffect(id: "selectedSegment", in: indicator)
                        }
                    }
                }
                .buttonStyle(.plain).accessibilityLabel(period.label)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(AppSpacing.xs).background(Color.primary.opacity(0.06), in: Capsule())
        .sensoryFeedback(.selection, trigger: selection)
    }
}

struct SectionHeader: View {
    let title, systemImage: String
    let gradientColors: [Color]

    var body: some View {
        HStack(spacing: AppSpacing.sm + 2) {
            Image(systemName: systemImage).font(.system(size: 16, weight: .semibold))
                .foregroundStyle(LinearGradient(diagonal: gradientColors))
            Text(title).font(.system(.headline, design: .rounded, weight: .bold))
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

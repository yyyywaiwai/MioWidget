import SwiftUI

struct OnboardingPage<Content: View, Action: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private let columnWidth: CGFloat = 384

    var pinsAction = false
    @ViewBuilder let content: (_ availableHeight: CGFloat) -> Content
    @ViewBuilder let action: Action

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 0) {
                        content(geometry.size.height)
                        if !pinsAction { primaryAction }
                    }
                    .frame(maxWidth: columnWidth, minHeight: geometry.size.height)
                    .padding(.horizontal, AppSpacing.xxl)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
                .clipped()
            }
            if pinsAction {
                primaryAction
                    .frame(maxWidth: columnWidth)
                    .padding(.horizontal, AppSpacing.xxl)
            }
        }
        .frame(maxHeight: horizontalSizeClass == .regular ? 760 : .infinity)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var primaryAction: some View {
        Group {
            if #available(iOS 26.0, *) {
                action.buttonStyle(.glassProminent)
            } else {
                action.buttonStyle(.borderedProminent)
            }
        }
        .controlSize(.large)
        .buttonBorderShape(.capsule)
        .font(.headline)
        .padding(.top, AppSpacing.xl)
        .padding(.bottom, horizontalSizeClass == .regular ? 36 : AppSpacing.lg)
    }
}

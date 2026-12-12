import SwiftUI

struct OnboardingFlowView: View {
    let viewModel: AppViewModel
    let onFinish: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            OnboardingPage { height in
                let compact = height < 700
                let iconSize: CGFloat = compact ? 84 : 104
                Spacer(minLength: AppSpacing.xxl).frame(maxHeight: 64)
                Image(.onboardingIcon)
                    .resizable()
                    .frame(width: iconSize, height: iconSize)
                    .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
                    .accessibilityHidden(true)
                Text("MioWidgetへようこそ")
                    .font(compact ? .title.bold() : .largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, AppSpacing.xl)

                VStack(alignment: .leading, spacing: AppSpacing.xxl) {
                    feature("データ残量をひと目で", symbol: "rectangle.3.group.fill", color: .blue,
                            detail: "ホーム画面やロック画面に、IIJmioのデータ残量を表示できます。")
                    feature("通信量をグラフで確認", symbol: "chart.bar.fill", color: .pink,
                            detail: "回線ごとに、日別・月別の通信量を見比べられます。")
                    feature("ログイン情報を保護", symbol: "lock.shield.fill", color: .teal,
                            detail: "ログイン情報はこの端末のキーチェーンに保存されます。")
                }
                .padding(.horizontal, AppSpacing.sm)
                .padding(.top, compact ? AppSpacing.xxl : 44)

                Spacer(minLength: 36)
                Text("個人が開発したIIJmioの非公式アプリです。\nご利用に伴うトラブルについて、開発者は一切の責任を負いかねます。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } action: {
                NavigationLink {
                    OnboardingLoginView(viewModel: viewModel, onFinish: onFinish)
                } label: {
                    Text("同意して次へ").frame(maxWidth: .infinity, minHeight: 28)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func feature(_ title: LocalizedStringKey, symbol: String, color: Color,
                         detail: LocalizedStringKey) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: AppSpacing.sm))
            : AnyLayout(HStackLayout(spacing: AppSpacing.lg))
        return layout {
            Image(systemName: symbol)
                .font(.title)
                .foregroundStyle(color.gradient)
                .frame(width: typeSize.isAccessibilitySize ? nil : 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

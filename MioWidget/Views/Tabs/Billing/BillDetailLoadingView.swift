import SwiftUI

struct BillDetailLoadingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                skeleton([0.35, 0.6])
                skeleton([0.3, 0.9, 0.75])
                skeleton([0.3, 0.85, 0.7, 0.8])
            }
            .padding().opacity(isPulsing ? 0.55 : 1)
        }
        .disabled(true)
        .accessibilityElement(children: .ignore).accessibilityLabel("請求明細を読み込み中")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever()) { isPulsing = true }
        }
    }

    private func skeleton(_ widths: [CGFloat]) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            ForEach(widths, id: \.self) { ratio in
                GeometryReader { proxy in
                    Capsule().fill(Color.primary.opacity(0.08)).frame(width: proxy.size.width * ratio)
                }
                .frame(height: 14)
            }
        }
        .padding().frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: AppRadius.md, elevation: .flat)
    }
}

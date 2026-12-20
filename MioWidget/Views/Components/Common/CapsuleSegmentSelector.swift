import SwiftUI

/// カプセル型セグメント選択の共通部品。利用量タブの期間選択と請求タブの取得先選択で共用する。
struct CapsuleSegmentSelector<Value: Hashable>: View {
    struct Segment: Identifiable {
        let value: Value
        let title: String
        let systemImage: String
        let gradient: [Color]

        var id: Value { value }
    }

    let segments: [Segment]
    @Binding var selection: Value

    @Namespace private var indicator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 0) {
            ForEach(segments) { segment in
                let selected = segment.value == selection
                Button {
                    selection = segment.value
                } label: {
                    HStack(spacing: AppSpacing.sm) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            Image(systemName: segment.systemImage)
                                .foregroundStyle(LinearGradient(diagonal: selected
                                    ? segment.gradient : [.secondary, .secondary]))
                        }
                        Text(segment.title)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(selected ? .primary : .secondary)
                    .padding(.vertical, AppSpacing.sm)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Capsule())
                    .background {
                        if selected {
                            Color.clear.dashboardControl()
                                .matchedGeometryEffect(id: "selectedSegment", in: indicator)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(segment.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(AppSpacing.xs)
        .background(.primary.opacity(0.065), in: Capsule())
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

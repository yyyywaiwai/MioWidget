import SwiftUI

struct BillingHighlightCard: View {
    let entry: BillSummaryResponse.BillEntry
    let gradientColors: [Color]
    let onSelect: (BillSummaryResponse.BillEntry) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var unpaid: Bool { entry.isUnpaid == true }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: AppSpacing.sm))
            : AnyLayout(HStackLayout(spacing: AppSpacing.sm))
        Button { onSelect(entry) } label: {
            VStack(alignment: .leading, spacing: AppSpacing.xl) {
                layout {
                    SectionHeader(title: "最新の請求", systemImage: "creditcard.fill", gradientColors: gradientColors)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if unpaid {
                        Label("未払い", systemImage: "exclamationmark.circle.fill")
                            .font(.subheadline.bold()).foregroundStyle(.red)
                    }
                }
                layout {
                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        Text("\(entry.formattedMonth)分").font(.subheadline).foregroundStyle(.secondary)
                        Text(entry.formattedAmount).billTotal()
                            .foregroundStyle(unpaid ? Color.red : Color.primary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: AppSpacing.xs) {
                        Text("明細を見る")
                        Image(systemName: "chevron.forward").font(.caption.bold())
                    }
                    .font(.subheadline.bold())
                    .padding(.horizontal, AppSpacing.lg)
                    .frame(minHeight: 44)
                    .dashboardControl(fallback: Color(.tertiarySystemFill))
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(AppSpacing.xl)
            .cardSurface()
            .contentShape(.rect(cornerRadius: AppRadius.xl))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(entry.formattedMonth)分の請求")
        .accessibilityValue(unpaid ? "\(entry.formattedAmount)、未払い" : entry.formattedAmount)
        .accessibilityHint("請求明細を開きます")
    }
}

extension Text {
    func billTotal() -> some View {
        font(.system(.largeTitle, design: .rounded, weight: .bold))
            .monospacedDigit().minimumScaleFactor(0.65).lineLimit(1)
    }
}

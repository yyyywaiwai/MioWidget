import SwiftUI

struct BillingHighlightCard: View {
    let entry: BillSummaryResponse.BillEntry?
    let accent: Color
    let onSelect: (BillSummaryResponse.BillEntry) -> Void

    var body: some View {
        if let entry {
            let unpaid = entry.isUnpaid == true
            let amount = entry.formattedAmount
            Button { onSelect(entry) } label: {
                DashboardCard(
                    title: "最新のご請求",
                    subtitle: unpaid ? "未払いのご請求があります" : "\(entry.formattedMonth)分のご請求はこちらです"
                ) {
                    HStack(alignment: .bottom) {
                        Text(amount).billTotal(unpaid: unpaid)
                            .accessibilityLabel("\(entry.formattedMonth)分のご請求")
                            .accessibilityValue(unpaid ? "\(amount)、未払い" : amount)
                        Spacer(minLength: AppSpacing.md)
                        VStack(alignment: .trailing, spacing: AppSpacing.sm) {
                            if unpaid {
                                Label("未払い", systemImage: "exclamationmark.circle.fill")
                                    .font(.system(.caption, design: .rounded, weight: .bold))
                                    .foregroundStyle(.red)
                                    .padding(.horizontal, AppSpacing.sm + 2).padding(.vertical, AppSpacing.xs)
                                    .background(Color.red.opacity(0.1), in: Capsule())
                            } else {
                                Image(systemName: "creditcard.fill").font(.system(size: 24))
                                    .foregroundStyle(accent.gradient).padding(AppSpacing.sm + 2)
                                    .background(accent.opacity(0.1), in: Circle())
                            }
                            HStack(spacing: AppSpacing.xs) {
                                Text("詳細を見る").font(.system(.caption2, design: .rounded, weight: .bold))
                                Image(systemName: "chevron.right").font(.system(.caption2, weight: .heavy))
                            }
                            .foregroundStyle(accent)
                        }
                        .accessibilityHidden(true)
                    }
                }
            }
            .buttonStyle(.plain).accessibilityHint("タップすると請求明細を開きます")
        } else {
            DashboardCard(title: "直近のご請求") { ChartPlaceholder(text: "請求データがありません") }
        }
    }
}

extension Text {
    func billTotal(unpaid: Bool = false) -> some View {
        font(.system(.largeTitle, design: .rounded, weight: .bold))
            .foregroundStyle(unpaid ? Color.red : Color.primary)
            .monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
    }
}

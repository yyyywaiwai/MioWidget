import SwiftUI

struct BillSummaryList: View {
    let bill: BillSummaryResponse
    let accent: Color
    let onSelect: (BillSummaryResponse.BillEntry) -> Void

    var body: some View {
        let entries = bill.billList.prefix(12)
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Text("直近の請求金額").font(.system(.headline, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    Button { onSelect(entry) } label: { row(entry) }
                        .buttonStyle(.plain).accessibilityHint("タップすると明細を開きます")
                    if entry.id != entries.last?.id { Divider() }
                }
            }
        }
    }

    private func row(_ entry: BillSummaryResponse.BillEntry) -> some View {
        let unpaid = entry.isUnpaid == true
        let amount = entry.formattedAmount
        return HStack(spacing: AppSpacing.md) {
            Image(systemName: unpaid ? "exclamationmark.circle.fill" : "doc.text.fill")
                .font(.system(size: 18, weight: .bold)).foregroundStyle(unpaid ? .red : accent)
                .frame(width: 28, height: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.formattedMonth).font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
                Text(unpaid ? "未払い" : "お支払い完了")
                    .font(.system(.caption2, design: .rounded, weight: unpaid ? .bold : .medium))
                    .foregroundStyle(unpaid ? Color.red : Color.secondary)
            }
            Spacer(minLength: AppSpacing.sm)
            Text(amount).font(.system(.body, design: .rounded, weight: .bold))
                .monospacedDigit().foregroundStyle(unpaid ? Color.red : Color.primary)
            Image(systemName: "chevron.right").font(.system(.caption2, weight: .bold))
                .foregroundStyle(.secondary).accessibilityHidden(true)
        }
        .contentShape(Rectangle()).padding(.vertical, AppSpacing.sm)
        .accessibilityElement(children: .ignore).accessibilityLabel(entry.formattedMonth)
        .accessibilityValue(unpaid ? "\(amount)、未払い" : amount)
    }
}

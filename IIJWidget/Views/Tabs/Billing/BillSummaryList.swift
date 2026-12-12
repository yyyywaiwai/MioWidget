import SwiftUI

struct BillSummaryList: View {
    let bill: BillSummaryResponse
    let onSelect: (BillSummaryResponse.BillEntry) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let entries = bill.billList.prefix(12)
        VStack(alignment: .leading, spacing: 0) {
            Text("請求履歴").font(.headline.bold())
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, AppSpacing.sm)
            ForEach(entries) { entry in
                Button { onSelect(entry) } label: { row(entry) }
                    .buttonStyle(.plain).accessibilityHint("請求明細を開きます")
                if entry.id != entries.last?.id { Divider() }
            }
        }
        .padding([.horizontal, .top], AppSpacing.xl)
        .padding(.bottom, AppSpacing.sm)
        .cardSurface()
    }

    private func row(_ entry: BillSummaryResponse.BillEntry) -> some View {
        let unpaid = entry.isUnpaid == true
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: AppSpacing.xs))
            : AnyLayout(HStackLayout(spacing: AppSpacing.sm))
        return HStack(spacing: AppSpacing.md) {
            if entry.isUnpaid == false {
                Image(systemName: "checkmark.circle.fill")
                    .font(.subheadline).foregroundStyle(.teal)
                    .accessibilityHidden(true)
            }
            layout {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(entry.formattedMonth).font(.body)
                    if unpaid {
                        Label("未払い", systemImage: "exclamationmark.circle.fill")
                            .font(.subheadline.bold()).foregroundStyle(.red)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(entry.formattedAmount)
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .monospacedDigit().foregroundStyle(unpaid ? Color.red : Color.primary)
            }
            Image(systemName: "chevron.forward")
                .font(.footnote.bold()).foregroundStyle(.tertiary).accessibilityHidden(true)
        }
        .padding(.vertical, AppSpacing.lg)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.formattedMonth)
        .accessibilityValue(entry.formattedAmount + (entry.isUnpaid.map { $0 ? "、未払い" : "、支払い済み" } ?? ""))
    }
}

import SwiftUI

struct BillDetailContentView: View {
    let detail: BillDetailResponse
    private let heading = Font.system(.headline, design: .rounded, weight: .bold)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    Text(detail.monthText).font(heading)
                    Text(detail.totalAmountText).billTotal()
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding()
                .cardSurface(cornerRadius: AppRadius.md)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(detail.monthText)の合計").accessibilityValue(detail.totalAmountText)

                if !detail.taxBreakdowns.isEmpty {
                    section("税区分", rows: detail.taxBreakdowns, tax: true) { tax in
                        row {
                            Text(tax.label)
                            if let label = tax.taxLabel, !label.isEmpty { caption(label) }
                        } amounts: {
                            Text(tax.amountText).bold()
                            if let amount = tax.taxAmountText { caption(amount) }
                        }
                    }
                }
                // 同額・同名の複数回線や明細行も省略しない。明細ページは請求月ごとに作り直す。
                ForEach(detail.sections.indices, id: \.self) { index in
                    let group = detail.sections[index]
                    section(group.title, rows: group.items, subtotal: group.subtotalText) { item in
                        row(item: true) {
                            Text(item.title).font(.subheadline.weight(.semibold))
                            if let detail = item.detail { caption(detail) }
                        } amounts: {
                            if let quantity = item.quantityText { caption("数量 \(quantity)") }
                            if let unit = item.unitPriceText { caption("単価 \(unit)") }
                            if let amount = item.amountText { Text(amount).font(.body.bold()) }
                        }
                    }
                }
            }
            .padding()
        }
    }

    private func section<Item, Content: View>(
        _ title: String, rows: [Item], tax: Bool = false, subtotal: String? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: tax ? AppSpacing.sm : AppSpacing.md) {
            Text(title).font(heading).accessibilityAddTraits(.isHeader)
            ForEach(rows.indices, id: \.self) { index in
                content(rows[index])
                if index != rows.indices.last { Divider() }
            }
            if let subtotal {
                row {
                    Text("小計").font(.subheadline).foregroundStyle(.secondary)
                } amounts: {
                    Text(subtotal).font(heading)
                }
            }
        }
        .padding().frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: AppRadius.md, elevation: tax ? .flat : .raised)
    }

    private func row<Label: View, Amounts: View>(
        item: Bool = false, @ViewBuilder label: () -> Label, @ViewBuilder amounts: () -> Amounts
    ) -> some View {
        HStack(alignment: item ? .top : .center, spacing: item ? AppSpacing.md : nil) {
            VStack(alignment: .leading, spacing: item ? AppSpacing.xs : nil, content: label)
            Spacer(minLength: AppSpacing.sm)
            VStack(alignment: .trailing, spacing: item ? AppSpacing.xs : nil, content: amounts)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
    }
}

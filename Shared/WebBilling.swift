import Foundation

enum WebBilling {
    static func summary(from data: Data) throws -> BillSummaryResponse {
        guard let response = try? JSONDecoder().decode(BillSummaryResponse.self, from: data) else {
            throw MemberSiteError.invalidResponse
        }

        // 会員サイトは月ごとの合計と、それを構成する全請求番号を返す。合計は二重加算しない。
        var seenMonths = Set<String>()
        var entries: [BillSummaryResponse.BillEntry] = []
        for bill in response.billList {
            guard let raw = bill.month?.trimmedOrNil,
                  let match = raw.wholeMatch(of: #/([0-9]{4})[年\/-]?([0-9]{1,2})月?/#),
                  let value = Int(match.2), (1...12).contains(value) else { continue }
            let month = String(match.1) + String(format: "%02d", value)
            var seenNumbers = Set<String>()
            let numbers = (bill.billNoList ?? []).compactMap(\.trimmedOrNil).filter { seenNumbers.insert($0).inserted }
            guard !numbers.isEmpty, seenMonths.insert(month).inserted else { continue }
            entries.append(.init(billingNumber: nil, month: month, totalAmount: bill.totalAmount,
                                 isUnpaid: bill.isUnpaid, billNoList: numbers))
        }
        guard response.billList.isEmpty || !entries.isEmpty else { throw MemberSiteError.invalidResponse }
        return .init(billList: entries.sorted { ($0.month ?? "") > ($1.month ?? "") })
    }

    static func detail(from data: Data) throws -> BillDetailResponse {
        guard let html = String(data: data, encoding: .utf8), !html.contains("システムエラー") else {
            throw MemberSiteError.invalidResponse
        }

        func blocks(_ tag: String, _ className: String) -> [String] {
            let pattern = #"(?i)<(\#(tag))\b[^>]*\bclass\s*=\s*['"][^'"]*(?<![\w-])\#(className)(?![\w-])[^'"]*['"][^>]*>(.*?)</\1>"#
            return html.fragments(pattern, group: 2)
        }

        guard let month = blocks("div", "bill-detail-top").first?.textLines.first,
              let amount = blocks("div|span", "bill-detail-price-num").first?.plainText().trimmedOrNil else {
            throw MemberSiteError.invalidResponse
        }
        let sections = blocks("table", "bill-detail-table").flatMap { parseSections($0) }
        guard !sections.isEmpty else { throw MemberSiteError.invalidResponse }

        let taxRows = blocks("table", "bill-detail-tax").flatMap(\.billRows)
        let taxes = taxRows.compactMap { row -> BillDetailResponse.TaxBreakdown? in
            let cells = row.billCells
            guard let label = cells.cell(0), let amount = cells.cell(1) else { return nil }
            return .init(label: label, amountText: amount, taxLabel: cells.cell(2), taxAmountText: cells.cell(3))
        }
        let yen = amount.filter { !$0.isWhitespace && !"¥￥円,".contains($0) }
        return .init(monthText: month, totalAmountText: amount, totalAmount: Int(yen),
                     taxBreakdowns: taxes, sections: sections)
    }

    private static func parseSections(_ table: String) -> [BillDetailResponse.Section] {
        var sections: [BillDetailResponse.Section] = []
        var title: String?
        var items: [BillDetailResponse.Item] = []
        var subtotal: String?

        func finishSection() {
            guard let title, !items.isEmpty else { return }
            sections.append(.init(title: title, items: items, subtotalText: subtotal))
        }

        for row in table.billRows {
            if row.contains("bill-detail-table-plan") {
                finishSection()
                title = row.plainText().trimmedOrNil
                items = []
                subtotal = nil
            } else if row.contains("bill-detail-table-total") {
                subtotal = row.capture(#"(?i)<td\b[^>]*bill-detail-table-r-sum[^>]*>(.*?)</td>"#)?.plainText().trimmedOrNil
            } else if title != nil, !row.contains("bill-detail-table-label") {
                let cells = row.billCells
                guard let lines = cells.first?.textLines, let name = lines.first else { continue }
                items.append(.init(title: name, detail: lines.dropFirst().joined(separator: " ").trimmedOrNil,
                                   quantityText: cells.cell(1), unitPriceText: cells.cell(2), amountText: cells.cell(3)))
            }
        }
        finishSection()
        return sections
    }
}

private extension String {
    var billRows: [String] { fragments(#"(?i)<tr\b[^>]*>.*?</tr>"#) }
    var billCells: [String] { fragments(#"(?i)<t[dh]\b[^>]*>(.*?)</t[dh]>"#, group: 1) }
    var textLines: [String] {
        plainText().split(whereSeparator: \.isNewline).compactMap { String($0).trimmedOrNil }
    }
}

private extension Array where Element == String {
    func cell(_ index: Int) -> String? { indices.contains(index) ? self[index].plainText().trimmedOrNil : nil }
}

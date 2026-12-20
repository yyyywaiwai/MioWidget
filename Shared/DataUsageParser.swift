import Foundation

protocol UsageEntry: Codable, Equatable, Identifiable where ID == String {
    var highSpeed: Double? { get }
    var lowSpeed: Double? { get }
    var unit: String { get }
    var note: String? { get }
    var hasData: Bool { get }
}

extension UsageEntry {
    var total: Double { hasData ? (highSpeed ?? 0) + (lowSpeed ?? 0) : 0 }
    var highSpeedText: String? { highSpeed.map { "\($0)\(unit)" } }
    var lowSpeedText: String? { lowSpeed.map { "\($0)\(unit)" } }

    // 一覧の数値と比較バーに同じ値を使う。欠測を実測のゼロとして扱わない。
    func displayedAmount(showsLowSpeed: Bool) -> Double? {
        guard hasData else { return nil }
        return showsLowSpeed && lowSpeed != nil ? total : highSpeed
    }
}

struct UsageService<Entry: UsageEntry>: Codable, Identifiable, Equatable {
    let lineID, titlePrimary: String
    let titleDetail: String?
    let entries: [Entry]
    var id: String { lineID }
}

typealias MonthlyUsageService = UsageService<MonthlyUsageEntry>
typealias DailyUsageService = UsageService<DailyUsageEntry>

// キャッシュ・ショートカット出力には単位を含む元のキーを維持する。
struct MonthlyUsageEntry: UsageEntry {
    let monthLabel: String
    let highSpeedGB, lowSpeedGB: Double?
    let note: String?
    let hasData: Bool
    var id: String { monthLabel }
    var highSpeed: Double? { highSpeedGB }
    var lowSpeed: Double? { lowSpeedGB }
    var unit: String { "GB" }

    init(monthLabel: String, highSpeedGB: Double?, lowSpeedGB: Double?, note: String?, hasData: Bool) {
        self.monthLabel = UsageDateLabel.normalize(monthLabel, components: 2)
        self.highSpeedGB = highSpeedGB
        self.lowSpeedGB = lowSpeedGB
        self.note = note
        self.hasData = hasData
    }
}

struct DailyUsageEntry: UsageEntry {
    let dateLabel: String
    var highSpeedMB, lowSpeedMB: Double?
    let note: String?
    let hasData: Bool
    var id: String { dateLabel }
    var highSpeed: Double? { highSpeedMB }
    var lowSpeed: Double? { lowSpeedMB }
    var unit: String { "MB" }

    init(dateLabel: String, highSpeedMB: Double?, lowSpeedMB: Double?, note: String?, hasData: Bool) {
        self.dateLabel = UsageDateLabel.normalize(dateLabel, components: 3)
        self.highSpeedMB = highSpeedMB
        self.lowSpeedMB = lowSpeedMB
        self.note = note
        self.hasData = hasData
    }
}

enum UsageDateLabel {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    static func normalize(_ label: String, components: Int) -> String {
        let values = label.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard values.count >= components, values[0] >= 1000, (1...12).contains(values[1]) else { return label }
        if components == 2 { return String(format: "%04d年%02d月", values[0], values[1]) }
        guard (1...31).contains(values[2]) else { return label }
        return String(format: "%04d年%02d月%02d日", values[0], values[1], values[2])
    }
}

struct DataUsageFormDescriptor { let hdoCode, csrfToken: String }
struct DataUsageLandingPage { let forms: [DataUsageFormDescriptor] }

struct DataUsageHTMLParser {
    let html: String

    func extractLandingPageForms() -> DataUsageLandingPage {
        DataUsageLandingPage(forms: html.fragments(#"<form[^>]*>.*?</form>"#).compactMap { form in
            let inputs = form.fragments(#"(?i)<input[^>]*>"#)
            func value(_ field: String) -> String? {
                inputs.first { ($0.attribute("name") ?? $0.attribute("id")) == field }?.attribute("value")
            }
            guard let code = value("hdoCode"), let csrf = value("_csrf") else { return nil }
            return .init(hdoCode: code, csrfToken: csrf)
        })
    }

    func parseDailyService(hdoCode: String) -> DailyUsageService? {
        guard let block = html.fragments(#"<div class="viewdata">.*?</table>\s*</div>"#).first,
              let title = block.capture(#"<div[^>]*class="[^"]*viewdata-title[^"]*"[^>]*>(.*?)</div>"#),
              let table = block.capture(#"<table class="viewdatatbl">(.*?)</table>"#) else { return nil }
        let lines = title.plainText(condense: false).split(whereSeparator: \.isNewline)
            .compactMap { String($0).trimmedOrNil }
        let entries = table.fragments(#"<tr[^>]*>.*?</tr>"#).compactMap { row -> DailyUsageEntry? in
            guard !row.contains("viewdata-header") else { return nil }
            if row.contains("viewdata-detail-cell-none") {
                guard let date = row.capture(#"<td[^>]*>(.*?)</td>"#) else { return nil }
                let note = row.capture(#"<td[^>]*colspan="2"[^>]*>(.*?)</td>"#)?.plainText()
                return .init(dateLabel: date.plainText(), highSpeedMB: nil, lowSpeedMB: nil, note: note?.trimmedOrNil, hasData: false)
            }
            let cells = row.fragments(#"<t[dh][^>]*>(.*?)</t[dh]>"#, group: 1)
            guard cells.count >= 3 else { return nil }
            return .init(dateLabel: cells[0].plainText(), highSpeedMB: cells[1].megabytes,
                         lowSpeedMB: cells[2].megabytes, note: nil, hasData: true)
        }
        return .init(lineID: hdoCode, titlePrimary: lines.first ?? "不明な回線",
                     titleDetail: lines.dropFirst().joined(separator: " / ").trimmedOrNil, entries: entries)
    }
}

// 会員サイトの利用量・請求明細に共通する HTML の読み取り。
extension String {
    func fragments(_ pattern: String, group: Int = 0) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .dotMatchesLineSeparators) else { return [] }
        let source = self as NSString
        return regex.matches(in: self, range: NSRange(location: 0, length: source.length))
            .map { source.substring(with: $0.range(at: group)) }
    }

    func capture(_ pattern: String) -> String? { fragments(pattern, group: 1).first }

    fileprivate func attribute(_ name: String) -> String? {
        capture(#"(?i)\#(name)\s*=\s*['"]([^'"]+)['"]"#)
    }

    func plainText(condense: Bool = true) -> String {
        guard contains(where: { $0.isWhitespace || $0 == "<" || $0 == "&" }) else { return self }
        var text = replacingOccurrences(of: #"(?i)<br\s*/?>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&yen;", with: "¥")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        if condense { text = text.replacingOccurrences(of: "[ \t]+", with: " ", options: .regularExpression) }
        return text.replacingOccurrences(of: " \n", with: "\n").replacingOccurrences(of: "\n ", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedOrNil: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    fileprivate var megabytes: Double? {
        let text = plainText().uppercased()
        let isGB = text.contains("GB")
        let digits = text.replacingOccurrences(of: isGB ? "GB" : "MB", with: "")
            .filter { $0 != "," && $0 != " " }
        guard let value = Double(digits), value.isFinite, value >= 0 else { return nil }
        return isGB ? value * 1024 : value
    }
}

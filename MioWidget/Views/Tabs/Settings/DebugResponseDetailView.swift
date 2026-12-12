import SwiftUI

struct DebugResponseDetailView: View {
    let record: DebugResponseRecord
    @State private var formatted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            record.header(detail: true).frame(maxWidth: .infinity, alignment: .leading)
            if record.formattedText != nil {
                Picker("", selection: $formatted) {
                    Text("生データ").tag(false)
                    Text("整形後").tag(true)
                }
                .pickerStyle(.segmented)
            }
            Divider()
            ScrollView {
                Text(formatted ? record.formattedText ?? record.rawText : record.rawText)
                    .debugContent().padding(.vertical, 4)
            }
            Spacer(minLength: 0)
        }
        .padding().navigationTitle(record.title).navigationBarTitleDisplayMode(.inline)
    }
}

extension Text {
    func debugContent() -> some View {
        font(.system(.body, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension DebugResponseRecord {
    func header(detail: Bool) -> some View {
        let tint: Color = category == .api ? .blue.opacity(detail ? 0.12 : 0.1) : .orange.opacity(detail ? 0.14 : 0.12)
        let badge = Text(category.rawValue).font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, detail ? 4 : 2)
            .background(tint, in: RoundedRectangle(cornerRadius: 8))
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(detail ? .headline : .subheadline.weight(.semibold))
                if !detail {
                    Spacer()
                    badge
                }
            }
            Text(path).font(.caption).foregroundStyle(.secondary).lineLimit(detail ? nil : 1)
            Text(detail ? "取得: \(capturedAt.debugTime)" : capturedAt.debugTime).font(.caption2).foregroundStyle(.secondary)
            if detail { badge }
        }
    }
}

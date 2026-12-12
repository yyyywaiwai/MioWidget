import SwiftUI

struct RefreshLogView: View {
    @State private var entries: [RefreshLogEntry] = []
    private let logStore = RefreshLogStore()

    var body: some View {
        List {
            if entries.isEmpty {
                EmptyLogRow(title: "記録がありません",
                            message: "ウィジェットの自動・手動更新が実行されるとここに履歴が表示されます。")
            } else {
                Section("最新50件") { ForEach(entries, content: entryRow) }
            }
        }
        .listStyle(.insetGrouped).navigationTitle("リフレッシュログ").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if !entries.isEmpty {
                    ConfirmButton(prompt: "ログをすべて削除しますか?", role: nil) {
                        logStore.clear()
                        entries = logStore.load()
                    } label: { Text("クリア") }
                }
            }
        }
        .onAppear { entries = logStore.load() }
        .refreshable { entries = logStore.load() }
    }

    private func entryRow(_ entry: RefreshLogEntry) -> some View {
        let success = entry.result == .success
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label(entry.result.displayName, systemImage: success ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(success ? .green : .red).labelStyle(.titleAndIcon)
                Text(entry.trigger.displayName).font(.subheadline.weight(.semibold))
                Spacer()
                Text(DateFormatter.localizedString(from: entry.date, dateStyle: .short, timeStyle: .medium))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let message = entry.message { Text(message).font(.caption).foregroundStyle(.secondary) }
        }
        .padding(.vertical, 2)
    }
}

struct EmptyLogRow: View {
    let title, message: String
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            Text(title).font(compact ? .subheadline : .headline)
            Text(message).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, compact ? 4 : 8)
    }
}

#Preview { NavigationStack { RefreshLogView() } }

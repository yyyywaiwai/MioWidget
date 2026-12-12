import SwiftUI

struct DebugToolsView: View {
    @State private var model: DebugToolsViewModel?

    var body: some View {
        List { if let model { sections(model) } }
            .navigationTitle("デバッグツール").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("再読込", action: reload) } }
            .onAppear(perform: reload)
    }

    private func reload() { model = DebugToolsViewModel() }

    @ViewBuilder private func sections(_ model: DebugToolsViewModel) -> some View {
        Section("ウィジェットキャッシュ") {
            ForEach(model.caches, id: \.title, content: cacheRow)
            clearButton("キャッシュを削除", prompt: "キャッシュを削除しますか?") {
                AppGroup.payload.clear()
                AppGroup.snapshot.clear()
            }
        }
        Section("レスポンス") {
            if model.responses.isEmpty {
                EmptyLogRow(title: "まだ記録がありません",
                            message: "最新取得を実行すると API / スクレイピングレスポンスがここに保存されます。", compact: true)
            }
            ForEach(model.responses) { record in
                NavigationLink { DebugResponseDetailView(record: record) } label: {
                    record.header(detail: false).padding(.vertical, 4)
                }
            }
            clearButton("レスポンスログをクリア", prompt: "レスポンスログを削除しますか?", action: DebugResponseStore.shared.clear)
                .disabled(model.responses.isEmpty)
        }
        Section("セッションCookie") {
            if model.cookies.isEmpty {
                Text("保存されている Cookie はありません").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(model.cookies, id: \.self) { cookie in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(cookie.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(cookie.domain).font(.caption).foregroundStyle(.secondary)
                    }
                    if let expiry = cookie.expiresDate {
                        Text("有効期限: \(expiry.debugTime)").font(.caption2).foregroundStyle(.secondary)
                    }
                    Text(cookie.value).font(.system(.footnote, design: .monospaced)).textSelection(.enabled).lineLimit(nil)
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func clearButton(_ title: String, prompt: String, action: @escaping () -> Void) -> some View {
        ConfirmButton(prompt: prompt) {
            action()
            reload()
        } label: {
            Label(title, systemImage: "trash").foregroundStyle(.red)
        }
    }

    @ViewBuilder private func cacheRow(_ cache: DebugToolsViewModel.Cache) -> some View {
        if let text = cache.text {
            NavigationLink {
                ScrollView { Text(text).debugContent().padding() }
                    .navigationTitle(cache.title).navigationBarTitleDisplayMode(.inline)
                    .background(Color(.systemGroupedBackground))
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(cache.title).font(.subheadline.weight(.semibold))
                    if let date = cache.updatedAt {
                        Text("更新: \(date.debugTime)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        } else {
            LabeledContent(cache.title) { Text("保存なし").foregroundStyle(.secondary).font(.footnote) }
        }
    }
}

extension Date {
    private static let debugFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()
    var debugTime: String { Self.debugFormatter.string(from: self) }
}

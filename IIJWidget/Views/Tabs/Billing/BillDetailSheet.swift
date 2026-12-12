import SwiftUI

struct BillDetailSheet: View {
    let viewModel: AppViewModel
    let entries: [BillSummaryResponse.BillEntry]
    @State private(set) var selected: BillSummaryResponse.BillEntry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            BillDetailPage(viewModel: viewModel, entry: selected)
                // 月ごとに状態と読み込みタスクを分離し、遅れた応答で別月の明細を上書きしない。
                .id(selected.id)
                .navigationTitle("\(selected.formattedMonth)の明細")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("閉じる") { dismiss() }
                    }
                    if entries.count > 1 {
                        ToolbarItem(placement: .primaryAction) {
                            Menu(selected.formattedMonth, systemImage: "calendar") {
                                Picker("表示する月を選択", selection: $selected) {
                                    ForEach(entries) { entry in
                                        Text(entry.formattedMonth).tag(entry.id == selected.id ? selected : entry)
                                    }
                                }
                                .pickerStyle(.inline)
                            }
                            .labelStyle(.titleAndIcon)
                            .accessibilityLabel("表示する月を選択")
                        }
                    }
                }
        }
    }
}

private struct BillDetailPage: View {
    let viewModel: AppViewModel
    let entry: BillSummaryResponse.BillEntry
    @State private var result: Result<BillDetailResponse, Error>?
    @State private var retry = 0

    var body: some View {
        ZStack {
            DashboardBackground()
            switch result {
            case .none: BillDetailLoadingView()
            case .success(let detail): BillDetailContentView(detail: detail)
            case .failure(let error):
                ContentUnavailableView {
                    Label("請求明細を取得できませんでした", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error.localizedDescription)
                } actions: {
                    Button("再読み込み") { retry += 1 }.buttonStyle(.borderedProminent)
                }
            }
        }
        .task(id: retry) {
            result = nil
            do {
                let detail = try await viewModel.fetchBillDetail(for: entry)
                if !Task.isCancelled { result = .success(detail) }
            } catch {
                guard !error.isRefreshCancellation else { return }
                result = .failure(error)
            }
        }
    }
}

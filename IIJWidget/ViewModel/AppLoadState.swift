import Foundation

enum AppLoadState {
    case ready, loading, failed(String, id: UUID = UUID())

    var isLoading: Bool { if case .loading = self { true } else { false } }
    var errorID: UUID? { if case .failed(_, let id) = self { id } else { nil } }
}

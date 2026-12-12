import SwiftUI

struct ContentView: View {
    @State private var viewModel = AppViewModel()
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var selectedSection: AppSection = .home
    @State private var isOnboardingPresented = false
    @State private var dismissedError: UUID?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let state = viewModel.state
        NavigationStack {
            MainTabView(viewModel: viewModel, selectedSection: $selectedSection,
                        hasCompletedOnboarding: $hasCompletedOnboarding) { isOnboardingPresented = true }
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button(action: viewModel.refreshManually) {
                            if state.isLoading { ProgressView().controlSize(.small) }
                            else { Label("最新取得", systemImage: "arrow.clockwise") }
                        }
                        .disabled(!viewModel.canSubmit)
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if case .failed(let message, let id) = state, id != dismissedError {
                        StateFeedbackBanner(message: message) { dismissedError = id }
                            .padding(.horizontal, AppSpacing.lg).padding(.vertical, AppSpacing.sm)
                            .padding(.bottom, AppSpacing.xl).transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .overlay { if state.isLoading && viewModel.payload == nil { LoadingOverlay() } }
                .navigationTitle(selectedSection.rawValue).navigationBarTitleDisplayMode(.inline)
        }
        .fullScreenCover(isPresented: $isOnboardingPresented) {
            OnboardingFlowView(viewModel: viewModel) {
                hasCompletedOnboarding = true
                isOnboardingPresented = false
            }
            .interactiveDismissDisabled()
        }
        .onChange(of: viewModel.hasStoredCredentials, initial: true) {
            if !hasCompletedOnboarding && !viewModel.hasStoredCredentials { isOnboardingPresented = true }
        }
        .task { await viewModel.triggerAutomaticRefreshIfNeeded() }
        .onChange(of: scenePhase) {
            if scenePhase == .active { Task { await viewModel.triggerAutomaticRefreshIfNeeded() } }
        }
        .sensoryFeedback(.error, trigger: state.errorID) { _, newID in newID != nil }
    }
}

#Preview { ContentView() }

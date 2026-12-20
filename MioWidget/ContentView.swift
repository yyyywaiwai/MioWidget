import SwiftUI

struct ContentView: View {
    @State private var viewModel = AppViewModel()
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var selectedSection: AppSection = .home
    @State private var isOnboardingPresented = false
    @State private var showingAnnouncements = false
    @State private var dismissedError: UUID?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let state = viewModel.state
        NavigationStack {
            MainTabView(viewModel: viewModel, selectedSection: $selectedSection,
                        hasCompletedOnboarding: $hasCompletedOnboarding) { isOnboardingPresented = true }
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if selectedSection == .home {
                            Button {
                                showingAnnouncements = true
                            } label: {
                                Label("IIJmioのお知らせ", systemImage: "bell")
                            }
                        }
                        Button {
                            let request = selectedSection == .billing ? viewModel.billingRequest : .manual
                            Task { await viewModel.refresh(request) }
                        } label: {
                            if state.isLoading { ProgressView().controlSize(.small) }
                            else { Label("最新取得", systemImage: "arrow.clockwise") }
                        }
                        .disabled(state.isLoading || !viewModel.canSubmit)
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
        .alert(HighSpeedError.alertTitle, isPresented: Binding(
            get: { state.highSpeedErrorMessage != nil && state.errorID != dismissedError },
            set: { if !$0 { dismissedError = state.errorID } }
        ), presenting: state.highSpeedErrorMessage) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message)
        }
        .sheet(isPresented: $showingAnnouncements) {
            MioAnnouncementsSheet(isMock: viewModel.isMock)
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

import SwiftUI

struct MainTabView: View {
    let viewModel: AppViewModel
    @Binding var selectedSection: AppSection
    @Binding var hasCompletedOnboarding: Bool
    let presentOnboarding: () -> Void

    var body: some View {
        TabView(selection: $selectedSection) {
            Group {
                HomeDashboardTab(viewModel: viewModel, presentOnboarding: presentOnboarding).tab(.home, "house")
                UsageListTab(viewModel: viewModel).tab(.usage, "chart.bar")
                BillingTabView(viewModel: viewModel).tab(.billing, "yensign")
                SettingsTab(viewModel: viewModel, hasCompletedOnboarding: $hasCompletedOnboarding,
                            presentOnboarding: presentOnboarding).tab(.settings, "gearshape")
            }
            .toolbarBackground(.ultraThinMaterial, for: .tabBar).toolbarBackground(.visible, for: .tabBar)
        }
        .task(id: selectedSection) {
            guard selectedSection == .usage else { return }
            await viewModel.refreshUsageHistory()
        }
    }
}

private extension View {
    func tab(_ section: AppSection, _ symbol: String) -> some View {
        tabItem { Label(section.rawValue, systemImage: symbol) }.tag(section)
    }
}

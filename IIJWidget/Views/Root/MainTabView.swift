import SwiftUI

struct MainTabView: View {
    let viewModel: AppViewModel
    @Binding var selectedSection: AppSection
    @Binding var hasCompletedOnboarding: Bool
    let presentOnboarding: () -> Void

    var body: some View {
        TabView(selection: $selectedSection) {
            HomeDashboardTab(viewModel: viewModel, presentOnboarding: presentOnboarding) {
                selectedSection = .billing
            }
            .tab(.home, "house")
            UsageListTab(viewModel: viewModel).tab(.usage, "chart.bar")
            BillingTabView(viewModel: viewModel).tab(.billing, "creditcard")
            SettingsTab(viewModel: viewModel, hasCompletedOnboarding: $hasCompletedOnboarding,
                        presentOnboarding: presentOnboarding).tab(.settings, "gearshape")
        }
        .task(id: selectedSection) {
            guard selectedSection == .usage else { return }
            await viewModel.refreshUsageHistory()
        }
    }
}

private extension View {
    @ViewBuilder func tab(_ section: AppSection, _ symbol: String) -> some View {
        let tab = tabItem { Label(section.rawValue, systemImage: symbol) }.tag(section)
        if #available(iOS 26.0, *) {
            tab
        } else {
            tab.toolbarBackground(.visible, for: .tabBar)
        }
    }
}

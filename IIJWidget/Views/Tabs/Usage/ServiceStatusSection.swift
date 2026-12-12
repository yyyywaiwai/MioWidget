import SwiftUI

struct ServiceStatusSection: View {
    let status: ServiceStatusResponse?
    @Binding var isExpanded: Bool

    var body: some View {
        if let status, !status.serviceInfoList.isEmpty {
            DisclosureGroup(isExpanded: $isExpanded) {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    ForEach(status.serviceInfoList) { item in
                        Divider()
                        VStack(alignment: .leading, spacing: AppSpacing.sm) {
                            LabeledContent("サービスコード", value: item.serviceCodePrefix ?? "—")
                            LabeledContent("プランコード", value: item.planCode ?? "—")
                            if let sims = item.simInfoList {
                                ForEach(sims) { sim in badge(sim) }
                            }
                        }
                        .font(.subheadline)
                    }
                }
                .padding(.top, AppSpacing.sm)
            } label: {
                SectionHeader(title: "回線ステータス", systemImage: "dot.radiowaves.left.and.right",
                              gradientColors: AccentPalette.forest.chartGradient)
            }
            .padding(AppSpacing.xl)
            .cardSurface()
        }
    }

    private func badge(_ sim: ServiceStatusResponse.ServiceStatus.SimInfo) -> some View {
        let active = sim.status == "利用中"
        let color: Color = active ? .green : .orange
        return HStack(spacing: AppSpacing.xs) {
            Image(systemName: active ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(color)
            Text("\(sim.simType ?? "SIM")・\(sim.status ?? "状態未取得")")
        }
        .font(.subheadline.weight(.medium))
        .accessibilityElement(children: .combine)
    }
}

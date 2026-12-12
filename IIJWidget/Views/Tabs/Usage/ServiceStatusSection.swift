import SwiftUI

struct ServiceStatusSection: View {
    let status: ServiceStatusResponse?
    @Binding var isExpanded: Bool

    var body: some View {
        if let status {
            DisclosureGroup(isExpanded: $isExpanded) {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    ForEach(status.serviceInfoList) { item in
                        VStack(alignment: .leading, spacing: AppSpacing.sm) {
                            code("サービスコード", icon: "tag.fill", value: item.serviceCodePrefix)
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            code("プランコード", icon: "doc.text.fill", value: item.planCode)
                                .font(.system(.caption, design: .rounded)).foregroundStyle(.secondary)
                            if let sims = item.simInfoList {
                                HStack(spacing: AppSpacing.sm) {
                                    ForEach(sims) { sim in badge(sim) }
                                }
                            }
                        }
                        .padding(AppSpacing.md).frame(maxWidth: .infinity, alignment: .leading)
                        .cardSurface(cornerRadius: AppRadius.sm, material: .ultraThinMaterial, elevation: .flat)
                    }
                }
                .padding(.top, AppSpacing.sm)
            } label: {
                SectionHeader(title: "回線ステータス", systemImage: "dot.radiowaves.left.and.right",
                              gradientColors: AccentPalette.forest.chartGradient)
            }
            .padding(AppSpacing.lg)
            .cardSurface(cornerRadius: AppRadius.lg, material: .ultraThinMaterial, elevation: .flat)
        }
    }

    private func code(_ label: String, icon: String, value: String?) -> some View {
        Text(value ?? "-").serviceIcon(icon)
            .accessibilityElement(children: .combine).accessibilityLabel(label)
    }

    private func badge(_ sim: ServiceStatusResponse.ServiceStatus.SimInfo) -> some View {
        let active = sim.status == "利用中"
        let color: Color = active ? .green : .orange
        return HStack(spacing: AppSpacing.xs) {
            Image(systemName: active ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 12))
            Text([sim.simType, sim.status].compactMap { $0 }.joined(separator: "・"))
                .font(.system(.caption, design: .rounded, weight: .medium))
        }
        .foregroundStyle(color)
        .padding(.horizontal, AppSpacing.sm).padding(.vertical, AppSpacing.xs)
        .background(color.opacity(0.12), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sim.simType ?? "SIM").accessibilityValue(sim.status ?? "状態未取得")
    }
}

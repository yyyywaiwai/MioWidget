import SwiftUI

extension RemainingDataPresentation {
    var home: some View {
        VStack(spacing: large && series.count < 4 ? 10 : 4) {
            header
            if let first = series.first {
                if small {
                    compact(first)
                } else if large && series.count == 1 {
                    expanded(first)
                } else if large || series.count == 1 {
                    ForEach(series) { item in
                        if item.id != first.id { Divider() }
                        row(item)
                    }
                } else {
                    HStack(spacing: 10) {
                        ForEach(series) { item in
                            if item.id != first.id { Divider() }
                            column(item)
                        }
                    }
                }
            } else {
                emptyState
            }
        }
        .fontDesign(.rounded)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.72)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        HStack(spacing: small && entry.showsHighSpeedToggle ? 4 : 6) {
            let compactLine = small && content == .balance ? series.first?.service : nil
            let billingSwitch = entry.showsHighSpeedToggle && content == .billing && entry.snapshot?.services.isEmpty == false
            if entry.showsHighSpeedToggle, let service = compactLine {
                speedToggle(service, style: .withLine)
            } else if small && billingSwitch {
                billingSpeedToggle
            } else {
                if compactLine == nil {
                    let accent = content == .balance ? entry.accentColors.monthlyChart : palette
                    Image(systemName: content.icon)
                        .foregroundStyle(LinearGradient(colors: accent.chartGradient, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .widgetAccentable()
                        .accessibilityHidden(true)
                }
                let title = compactLine.map(lineName) ?? (small ? content.compactTitle : content.title)
                Text(small && isRefreshing && !series.isEmpty ? "更新中" : title)
                    .font(.system(size: small ? 13 : 15, weight: .bold))
            }
            Spacer(minLength: 0)
            if !small, let snapshot = entry.snapshot, !series.isEmpty {
                Group {
                    if isRefreshing {
                        Text("更新中")
                    } else if showsSuccess {
                        Text("更新完了")
                    } else {
                        Text(updateTime(snapshot))
                    }
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
            }
            if !small && billingSwitch {
                billingSpeedToggle
            }
            refreshButton
        }
    }

    private var billingSpeedToggle: some View {
        WidgetHighSpeedToggle(snapshot: entry.snapshot, date: entry.date, lineID: entry.lineIDs.first)
    }

    private func updateTime(_ snapshot: WidgetSnapshot) -> String {
        func clock(_ date: Date) -> String {
            Calendar.current.isDate(date, inSameDayAs: entry.date)
                ? date.formatted(.dateTime.hour().minute())
                : date.formatted(.dateTime.month().day().hour().minute())
        }
        if content == .monthly || content == .billing {
            return clock(snapshot.historyFetchedAt ?? snapshot.fetchedAt)
        }
        // 複数回線なら古い側の時刻を表示し、一部の取得だけで全回線を最新に見せない。
        let lines = series.compactMap(\.service)
        let remaining = lines.compactMap(\.remainingFetchedAt).min()
        let daily = lines.compactMap(\.dailyFetchedAt).min()
        let today = series.compactMap { item in
            item.samples.last?.value == nil ? nil : item.service?.todayFetchedAt
        }.min()
        if content == .balance, let remaining {
            if let today, clock(remaining) != clock(today) {
                return "残量 \(clock(remaining))  今日 \(clock(today))"
            }
            return clock(remaining)
        }
        if let today, let daily, clock(today) != clock(daily) {
            return "今日 \(clock(today))  履歴 \(clock(daily))"
        }
        return (today ?? daily).map(clock) ?? ""
    }

    @ViewBuilder private func compact(_ item: WidgetSeries) -> some View {
        if content == .balance, let service = item.service {
            if service.remainingRatio != nil {
                GeometryReader { geometry in
                    ring(service, size: min(geometry.size.width, geometry.size.height), showsAmount: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                VStack(spacing: 2) {
                    Text("残量").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                    balance(service, size: 28)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            usage(item, size: 14)
        } else {
            column(item)
        }
    }

    // 横長の2回線表示。カードを入れ子にせず、中央の罫線だけで回線を分ける。
    @ViewBuilder private func column(_ item: WidgetSeries) -> some View {
        if content == .balance, let service = item.service {
            VStack(spacing: entry.showsHighSpeedToggle ? 3 : 5) {
                lineLabel(service)
                HStack(spacing: 6) {
                    ring(service, size: 44)
                    balance(service, size: 22)
                }
                .frame(minHeight: 44)
                usage(item, size: 14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                if let service = item.service { lineLabel(service) }
                usage(item, size: small ? 21 : 20)
                bars(item)
            }
        }
    }

    private func row(_ item: WidgetSeries) -> some View {
        let roomy = series.count < 3
        return HStack(spacing: roomy ? 16 : 10) {
            if content == .balance, let service = item.service {
                let size: CGFloat = roomy ? 76 : series.count == 4 ? 50 : 60
                if service.remainingRatio != nil {
                    ring(service, size: size)
                } else if series.contains(where: { $0.service?.remainingRatio != nil }) {
                    // 割合を表示できない行も、ほかの回線と数値とグラフの位置をそろえる。
                    Image(systemName: "simcard")
                        .font(.system(size: size * 0.52, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: size, height: size)
                        .accessibilityHidden(true)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                if let service = item.service { lineLabel(service) }
                if content == .balance, let service = item.service {
                    balance(service, size: roomy ? 28 : 22)
                    if roomy, let total = service.totalCapacityGB {
                        Text("全 \(total, specifier: "%.1f") GB")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                } else {
                    usage(item, size: roomy ? 23 : 18, vertical: roomy)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 6) {
                if content == .balance { usage(item, size: roomy ? 16 : 14) }
                bars(item, labels: content != .balance)
                    .frame(maxHeight: roomy ? (large ? 94 : 74) : 46)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxHeight: .infinity)
    }

    private func expanded(_ item: WidgetSeries) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 18) {
                if content == .balance, let service = item.service {
                    ring(service, size: 110)
                }
                VStack(alignment: .leading, spacing: 5) {
                    if let service = item.service { lineLabel(service) }
                    if content == .balance, let service = item.service {
                        balance(service, size: 34)
                        if let total = service.totalCapacityGB {
                            Text("全 \(total, specifier: "%.1f") GB")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    } else {
                        usage(item, size: 34, vertical: true)
                    }
                }
            }
            Divider()
            HStack {
                Text(content == .monthly || content == .billing ? "月別推移" : "直近7日間")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                if content == .balance { usage(item, size: 16) }
            }
            bars(item, values: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func lineLabel(_ service: WidgetServiceSnapshot) -> some View {
        if entry.showsHighSpeedToggle {
            HStack(spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    if series.count == 1 { Text(lineName(service)) }
                    Text(shortLineName(service))
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                speedToggle(service)
            }
        } else {
            Text(lineName(service)).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
        }
    }

    private func shortLineName(_ service: WidgetServiceSnapshot) -> String {
        entry.snapshot?.shortLineName(for: service) ?? lineName(service)
    }

    private func speedToggle(_ service: WidgetServiceSnapshot, style: WidgetHighSpeedToggle.Style = .compact) -> some View {
        // 表示用に先頭回線へフォールバックしても、操作は構成で指定された回線に限る。
        let selected = entry.lineIDs.isEmpty || entry.lineIDs.contains(service.id)
        return WidgetHighSpeedToggle(snapshot: entry.snapshot, date: entry.date,
                                     lineID: selected ? service.id : "", style: style)
    }

    private func balance(_ service: WidgetServiceSnapshot, size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(service.remainingGB.map { String(format: "%.2f", $0) } ?? "—")
                .font(.system(size: size, weight: .bold))
            if service.remainingGB != nil {
                Text("GB").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("残量")
        .accessibilityValue(service.remainingGB.map { String(format: "%.2f GB", $0) } ?? "未取得")
        .accessibilityHidden(service.remainingRatio != nil)
    }

    private func usage(_ item: WidgetSeries, size: CGFloat, vertical: Bool = false) -> some View {
        let layout = vertical || content == .billing
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 5))
        return layout {
            Text(period(item)).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            Text(amount(item.samples.last?.value)).font(.system(size: size, weight: .bold))
                .accessibilityLabel(item.samples.last?.value == nil ? "未取得" : amount(item.samples.last?.value))
        }
        .accessibilityElement(children: .combine)
    }

    private var emptyState: some View {
        VStack(spacing: 5) {
            Image(systemName: isRefreshing ? "arrow.triangle.2.circlepath" : "antenna.radiowaves.left.and.right.slash")
                .font(.title3).foregroundStyle(.secondary)
            Text(isRefreshing ? "更新中" : "データ未取得").font(.subheadline.bold())
            if !isRefreshing {
                Text("アプリで最新取得").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

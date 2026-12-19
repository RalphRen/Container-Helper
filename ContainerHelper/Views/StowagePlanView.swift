//
//  StowagePlanView.swift
//  ContainerHelper
//
//  单个贝位组的舱位平面图页：只显示一组（统称 Bay02 等），
//  01、03 两个贝位上下排列并同步横向滚动；
//  20 尺蓝色、40 尺紫色；40 尺箱记录在 02 贝位，显示在 03 贝位，
//  并在 01 贝位对应位置画 X。页面下方列出本组冷箱情况。
//

import SwiftUI

struct StowagePlanView: View {
    @Environment(ReeferStore.self) private var store
    let group: BayGroup

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                planCard
                listCard
                if store.hasDangerousCargo {
                    dangerousListCard
                }
            }
            .padding()
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(group.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 舱位平面图

    private var planCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            legend
            ScrollView(.horizontal, showsIndicators: true) {
                if store.layout.isSpecial(group) {
                    StowageGrid(bay: group.fortyFootBay, fortyFootBay: group.fortyFootBay, showsFortyAsX: false)
                        .padding(.vertical, 4)
                } else {
                    VStack(alignment: .leading, spacing: 16) {
                        StowageGrid(bay: group.twentyFootBayA, fortyFootBay: group.fortyFootBay, showsFortyAsX: true)
                        StowageGrid(bay: group.twentyFootBayB, fortyFootBay: group.fortyFootBay, showsFortyAsX: false)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12))
    }

    private var legend: some View {
        HStack(spacing: 14) {
            if !store.layout.isSpecial(group) {
                legendItem(color: .blue, label: "20 尺")
            }
            legendItem(color: .purple, label: "40 尺")
            if store.hasDangerousCargo {
                legendItem(color: .red, label: "危险品")
            }
            legendItem(color: Color(uiColor: .tertiarySystemFill), label: "空位")
            if !store.layout.isSpecial(group) {
                HStack(spacing: 4) {
                    Text("X").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    Text("占位").foregroundStyle(.secondary)
                }
            }
        }
        .font(.caption)
    }

    private func legendItem(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 10, height: 10)
            Text(label).foregroundStyle(.secondary)
        }
    }

    // MARK: - 本组冷箱列表

    private var listCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("本组冷箱（\(store.containers(in: group).count) 个）")
                .font(.headline)
                .padding(.bottom, 4)
            ForEach(store.containers(in: group)) { container in
                NavigationLink(value: container) {
                    GroupContainerRow(container: container)
                }
                .buttonStyle(.plain)
                Divider()
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - 本组危险品列表（独立组，位于冷箱列表之后）

    private var dangerousListCard: some View {
        let dgList = store.dangerousContainers(in: group)
        return VStack(alignment: .leading, spacing: 4) {
            Text("本组危险品（\(dgList.count) 个）")
                .font(.headline)
                .padding(.bottom, 4)
            if dgList.isEmpty {
                Text("无")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(dgList) { dg in
                    NavigationLink(value: dg) {
                        DangerousContainerRow(container: dg)
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - 单个贝位的舱位网格

struct StowageGrid: View {
    @Environment(ReeferStore.self) private var store
    /// 本网格显示的 20 尺贝位（如 01 或 03）
    let bay: String
    /// 本组的 40 尺贝位（如 02）
    let fortyFootBay: String
    /// true = 40 尺箱在此网格画 X（01 贝位），false = 显示箱号（03 贝位）
    let showsFortyAsX: Bool

    private let cellWidth: CGFloat = 40
    private let cellHeight: CGFloat = 28
    private let labelWidth: CGFloat = 26

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Bay\(bay)")
                .font(.subheadline.weight(.semibold))
            VStack(spacing: 2) {
                headerRow
                ForEach(store.layout.deckTierNumbers, id: \.self) { tier in
                    tierRow(tier)
                }
                if store.layout.showsHoldTiers,
                   !store.layout.deckTierNumbers.isEmpty,
                   !store.layout.holdTierNumbers.isEmpty {
                    hatchDivider
                }
                if store.layout.showsHoldTiers {
                    ForEach(store.layout.holdTierNumbers, id: \.self) { tier in
                        tierRow(tier)
                    }
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 2) {
            Color.clear
                .frame(width: labelWidth, height: 14)
            ForEach(store.layout.rowNumbers, id: \.self) { row in
                Text(row)
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: cellWidth, height: 14)
            }
        }
    }

    private func tierRow(_ tier: String) -> some View {
        HStack(spacing: 2) {
            Text(tier)
                .font(.system(size: 8, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: labelWidth, height: cellHeight)
            ForEach(store.layout.rowNumbers, id: \.self) { row in
                cell(row: row, tier: tier)
            }
        }
    }

    private var hatchDivider: some View {
        HStack(spacing: 2) {
            Text("舱盖")
                .font(.system(size: 7))
                .foregroundStyle(.tertiary)
                .frame(width: labelWidth, height: 12)
            Rectangle()
                .fill(Color(uiColor: .separator))
                .frame(height: 1)
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func cell(row: String, tier: String) -> some View {
        if let container = store.container(bay: bay, row: row, tier: tier) {
            filledCell(container, number: container.containerNumber,
                       color: store.isFortyFoot(container) ? .purple : .blue)
        } else if let forty = store.container(bay: fortyFootBay, row: row, tier: tier) {
            if showsFortyAsX {
                placeholderCell
            } else {
                filledCell(forty, number: forty.containerNumber,
                           color: store.isFortyFoot(forty) ? .purple : .blue)
            }
        } else if showsFortyAsX,
                  store.dangerousContainer(bay: fortyFootBay, row: row, tier: tier) != nil {
            // 40 尺危险品箱：与 40 尺冷箱一致，在 20 尺 A Bay 画占位符；红色箱体画在 B Bay
            placeholderCell
        } else if let dg = dangerousContainer(row: row, tier: tier) {
            filledCell(dg, number: dg.containerNumber, color: .red)
        } else {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(uiColor: .tertiarySystemFill))
                .frame(width: cellWidth, height: cellHeight)
        }
    }

    /// 本格应显示的危险品箱（红色箱体）：优先匹配本网格贝位（20 尺）；
    /// 40 尺贝位（如 02）的危险品画在后一 Bay（03）网格中，
    /// 其在 20 尺 A Bay（01）的占位符由 cell() 单独处理。
    private func dangerousContainer(row: String, tier: String) -> DangerousContainer? {
        if let dg = store.dangerousContainer(bay: bay, row: row, tier: tier) {
            return dg
        }
        if !showsFortyAsX, bay != fortyFootBay,
           let dg = store.dangerousContainer(bay: fortyFootBay, row: row, tier: tier) {
            return dg
        }
        return nil
    }

    /// R6：通用填充单元格（冷箱与危险品共用，颜色由调用方决定）
    private func filledCell<C: Identifiable & Hashable>(_ container: C,
                                                        number: String,
                                                        color: Color) -> some View {
        NavigationLink(value: container) {
            Text(String(number.suffix(5)))
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(.white)
                .frame(width: cellWidth, height: cellHeight)
                .background(color, in: RoundedRectangle(cornerRadius: 3))
                .clipped()
        }
        .buttonStyle(.plain)
    }

    private var placeholderCell: some View {
        Text("X")
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundStyle(.secondary)
            .frame(width: cellWidth, height: cellHeight)
            .background(Color(uiColor: .quaternarySystemFill), in: RoundedRectangle(cornerRadius: 3))
    }
}

// MARK: - 本组冷箱列表行（箱号文字保持默认颜色，仅尺寸标签着色）

struct GroupContainerRow: View {
    @Environment(ReeferStore.self) private var store
    let container: ReeferContainer

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(container.containerNumber)
                    .font(.subheadline.weight(.semibold).monospaced())
                Text(container.position)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            sizeBadge
            if let temp = container.temperature {
                Text(String(format: "%.1f°C", temp))
                    .font(.subheadline.monospacedDigit())
            } else {
                Text("—")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let text = container.ventilationListText {
                Text(text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var sizeBadge: some View {
        // M9：按尺寸分类显示，无效贝位不再被当作 20 尺
        let size = store.layout.containerSize(bay: container.bay)
        let text: String
        let color: Color
        switch size {
        case .fortyFoot: text = "40 尺"; color = .purple
        case .twentyFoot: text = "20 尺"; color = .blue
        case .invalid: text = "未知"; color = .gray
        }
        return Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}

// MARK: - 危险品箱列表行（不区分大小箱）

struct DangerousContainerRow: View {
    let container: DangerousContainer

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(container.containerNumber)
                    .font(.subheadline.weight(.semibold).monospaced())
                Text(container.position)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("危险品")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.red.opacity(0.15), in: Capsule())
                .foregroundStyle(.red)
            if !container.unNoImoClass.isEmpty {
                Text(container.unNoImoClass)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

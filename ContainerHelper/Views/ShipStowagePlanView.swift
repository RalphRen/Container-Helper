//
//  ShipStowagePlanView.swift
//  ContainerHelper
//
//  全船集装箱的单组详情页：大网格（含箱号）+ 本组集装箱列表。
//

import SwiftUI

struct ShipStowagePlanView: View {
    @Environment(ReeferStore.self) private var store
    let group: BayGroup
    @State private var showReeferOnly = false
    @State private var showDangerousOnly = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                planCard
                listCard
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
                if store.isShipSpecial(group) {
                    ShipStowageGrid(bay: group.fortyFootBay, fortyFootBay: group.fortyFootBay,
                                    showsFortyAsX: false, showsText: true)
                        .padding(.vertical, 4)
                } else {
                    VStack(alignment: .leading, spacing: 16) {
                        ShipStowageGrid(bay: group.twentyFootBayA, fortyFootBay: group.fortyFootBay,
                                        showsFortyAsX: true, showsText: true)
                        ShipStowageGrid(bay: group.twentyFootBayB, fortyFootBay: group.fortyFootBay,
                                        showsFortyAsX: false, showsText: true)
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
            legendItem(color: .red, label: "危险品")
            legendItem(color: .purple, label: "冷箱 40 尺")
            legendItem(color: .blue, label: "冷箱 20 尺")
            legendItem(color: Color(uiColor: .systemGray3), label: "干箱")
            legendItem(color: Color(uiColor: .tertiarySystemFill), label: "空位")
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

    // MARK: - 本组集装箱列表

    private var groupContainers: [ShipContainer] { store.shipContainers(in: group) }

    private var filteredContainers: [ShipContainer] {
        guard showReeferOnly || showDangerousOnly else { return groupContainers }
        return groupContainers.filter {
            (showReeferOnly && $0.isReefer) || (showDangerousOnly && $0.isDangerous)
        }
    }

    private var listTitle: String {
        let total = groupContainers.count
        if showReeferOnly || showDangerousOnly {
            return "本组集装箱（\(filteredContainers.count)/\(total) 个）"
        }
        return "本组集装箱（\(total) 个）"
    }

    private var listCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(listTitle)
                    .font(.headline)
                Spacer()
                filterButton("冷箱", isOn: showReeferOnly, tint: .purple) {
                    showReeferOnly.toggle()
                }
                filterButton("危险品", isOn: showDangerousOnly, tint: .red) {
                    showDangerousOnly.toggle()
                }
            }
            .padding(.bottom, 4)

            if filteredContainers.isEmpty {
                Text("无匹配集装箱")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } else {
                ForEach(filteredContainers) { container in
                    ShipContainerRow(container: container)
                    Divider()
                }
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12))
    }

    private func filterButton(_ title: String, isOn: Bool, tint: Color,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(isOn ? tint : Color(uiColor: .tertiarySystemFill), in: Capsule())
                .foregroundStyle(isOn ? .white : .secondary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 全船集装箱列表行

struct ShipContainerRow: View {
    let container: ShipContainer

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
            if container.isDangerous {
                Text("危险品")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.red.opacity(0.15), in: Capsule())
                    .foregroundStyle(.red)
            }
            if container.isReefer {
                Text(container.size.label)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(container.size.color.opacity(0.15), in: Capsule())
                    .foregroundStyle(container.size.color)
                if let temp = container.temperature {
                    Text(String(format: "%.1f°C", temp))
                        .font(.subheadline.monospacedDigit())
                }
            } else if container.size != .unknown {
                Text(container.size.label)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.gray.opacity(0.15), in: Capsule())
                    .foregroundStyle(.gray)
                if !portText.isEmpty {
                    Text(portText)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
            }
            if !container.unNoImoClass.isEmpty {
                Text(container.unNoImoClass)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    /// 装港/卸港（如 SGSIN/AUSYD）；字段无数据或读取异常时返回空串，不显示
    private var portText: String {
        [container.pol, container.pod]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "/")
    }
}

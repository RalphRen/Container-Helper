//
//  ReeferDetailView.swift
//  ContainerHelper
//
//  冷藏箱详情页：展示并允许修改温度、舱位；通风只读显示；舱位组末位附当前 Bay 位置缩略图。
//

import SwiftUI

struct ReeferDetailView: View {
    @Environment(ReeferStore.self) private var store
    let containerNumber: String
    /// 通风只读文案（详情显示：无 / 关 / 原值）
    let ventilationText: String

    @State private var bay: String
    @State private var row: String
    @State private var tier: String
    @State private var temperatureText: String
    @State private var isShowingCommitAlert = false
    @State private var commitAlertTitle = "提示"
    @State private var commitAlertMessage = ""
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case bay, row, tier, temperature
    }

    init(container: ReeferContainer) {
        self.containerNumber = container.containerNumber
        self.ventilationText = container.ventilationDetailText
        _bay = State(initialValue: container.bay)
        _row = State(initialValue: container.row)
        _tier = State(initialValue: container.tier)
        _temperatureText = State(initialValue: container.temperature.map { String(format: "%.1f", $0) } ?? "")
    }

    var body: some View {
        List {
            Section {
                ContainerHeader(position: position, containerNumber: containerNumber)
            }

            Section("位置") {
                HStack {
                    Text("Bay").foregroundStyle(.secondary)
                    Spacer()
                    TextField("", text: $bay)
                        .multilineTextAlignment(.trailing)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .bay)
                }
                HStack {
                    Text("Row").foregroundStyle(.secondary)
                    Spacer()
                    TextField("", text: $row)
                        .multilineTextAlignment(.trailing)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .row)
                }
                HStack {
                    Text("Tier").foregroundStyle(.secondary)
                    Spacer()
                    TextField("", text: $tier)
                        .multilineTextAlignment(.trailing)
                        .keyboardType(.numberPad)
                        .focused($focusedField, equals: .tier)
                }
                InfoRow(label: "位置", value: position)
                PositionThumbnail(bay: stowagePosition.bay, row: stowagePosition.row, tier: stowagePosition.tier)
            }

            Section("冷箱信息") {
                HStack {
                    Text("温度 (°C)").foregroundStyle(.secondary)
                    Spacer()
                    TextField("", text: $temperatureText)
                        .multilineTextAlignment(.trailing)
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .temperature)
                }
                InfoRow(label: "通风", value: ventilationText)
            }
        }
        .navigationTitle(containerNumber)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    commit()
                    focusedField = nil
                }
            }
        }
        .onDisappear { commit() }
        .alert(commitAlertTitle, isPresented: $isShowingCommitAlert) {
            Button("好", role: .cancel) {}
        } message: {
            Text(commitAlertMessage)
        }
    }

    /// R12：位置格式化复用 StowagePosition，不再本地拼接/补零
    private var stowagePosition: StowagePosition { StowagePosition(bay: bay, row: row, tier: tier) }
    private var position: String { stowagePosition.string }

    /// S6：提交前先校验全部输入；任一无效则弹窗提示且不提交，
    /// 避免无效位置被补成 "00"、非法温度被清成 nil 而静默覆盖有效数据。
    private func commit() {
        let current = store.container(byNumber: containerNumber)

        guard let nb = validatedPosition(bay, fallback: current?.bay),
              let nr = validatedPosition(row, fallback: current?.row),
              let nt = validatedPosition(tier, fallback: current?.tier) else {
            isShowingCommitAlert = true
            return
        }

        let trimmedTemp = temperatureText.trimmingCharacters(in: .whitespaces)
        let temp: Double?
        if trimmedTemp.isEmpty {
            temp = nil
        } else if let value = Self.parseTemperature(trimmedTemp) {
            temp = value
        } else {
            commitAlertTitle = "无法保存修改"
            commitAlertMessage = "温度格式无效：\(temperatureText)"
            isShowingCommitAlert = true
            return
        }

        switch store.updateContainer(
            number: containerNumber,
            bay: nb, row: nr, tier: nt,
            temperature: temp
        ) {
        case .success:
            break
        case .successWithWarning(let message):
            // S7：舱位冲突仅提示，修改已保存
            commitAlertTitle = "修改已保存（提示）"
            commitAlertMessage = message
            isShowingCommitAlert = true
        case .failed(let message):
            commitAlertTitle = "无法保存修改"
            commitAlertMessage = message
            isShowingCommitAlert = true
            return
        }

        bay = nb
        row = nr
        tier = nt
    }

    /// 位置字段校验：空 = 保留原值；1–2 位数字 = 补零返回；其它 = nil 并记录错误
    private func validatedPosition(_ text: String, fallback: String?) -> String? {
        if text.isEmpty {
            if let fallback { return fallback }
            commitAlertTitle = "无法保存修改"
            commitAlertMessage = "位置字段为空且未找到原数据，更新已取消"
            return nil
        }
        guard text.allSatisfy({ $0.isNumber }), (1...2).contains(text.count) else {
            commitAlertTitle = "无法保存修改"
            commitAlertMessage = "位置字段无效：\(text)（应为 1–2 位数字）"
            return nil
        }
        return String(format: "%02d", Int(text) ?? 0)
    }

    /// S6：温度解析，兼容 Unicode 减号与本地化小数点（，/，→ .），失败返回 nil
    private static func parseTemperature(_ text: String) -> Double? {
        var t = text
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "，", with: ".")
            .replacingOccurrences(of: ",", with: ".")
        t = t
            .replacingOccurrences(of: "°C", with: "")
            .replacingOccurrences(of: "℃", with: "")
            .replacingOccurrences(of: "°", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return nil }
        return Double(t)
    }

}

// MARK: - 当前 Bay 位置缩略图（仅显示舱面或舱内对应部分）

struct PositionThumbnail: View {
    @Environment(ReeferStore.self) private var store
    let bay: String
    let row: String
    let tier: String
    /// 高亮颜色；nil 时按冷箱尺寸（蓝/紫）着色，传入颜色则统一使用该色（如危险品红）
    var highlightColor: Color? = nil

    private let cellSize: CGFloat = 20
    private let labelWidth: CGFloat = 18

    private var tierNumbers: [String] {
        store.layout.isDeck(tier: tier) ? store.layout.deckTierNumbers : store.layout.holdTierNumbers
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Bay\(bay) 位置")
                .font(.caption)
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(spacing: 1) {
                    HStack(spacing: 1) {
                        Color.clear.frame(width: labelWidth, height: 10)
                        ForEach(store.layout.rowNumbers, id: \.self) { r in
                            Text(r)
                                .font(.system(size: 6, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: cellSize, height: 10)
                        }
                    }
                    ForEach(tierNumbers, id: \.self) { t in
                        HStack(spacing: 1) {
                            Text(t)
                                .font(.system(size: 6, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: labelWidth, height: cellSize)
                            ForEach(store.layout.rowNumbers, id: \.self) { r in
                                cell(row: r, tier: t)
                            }
                        }
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    /// R7：先计算填充色，统一创建一次视图，避免两个分支重复绘制
    private func cell(row r: String, tier t: String) -> some View {
        let color: Color = (r == row && t == tier)
            ? (highlightColor ?? (store.layout.isFortyFoot(bay: bay) ? .purple : .blue))
            : Color(uiColor: .tertiarySystemFill)
        return RoundedRectangle(cornerRadius: 2)
            .fill(color)
            .frame(width: cellSize, height: cellSize)
    }
}

// MARK: - 简单的“标签 — 值”信息行

struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top) {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
        }
    }
}

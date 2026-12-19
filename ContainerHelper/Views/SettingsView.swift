//
//  SettingsView.swift
//  ContainerHelper
//
//  设置页：按船型大小指定贝位组数、列数、舱内/舱面层数，以及是否显示舱内。
//

import SwiftUI

struct SettingsView: View {
    @Environment(ReeferStore.self) private var store
    @State private var specialBayText = ""

    var body: some View {
        @Bindable var store = store
        Form {
            Section("船舶数据") {
                Stepper("Bay数：\(store.layout.bayGroupCount)",
                        value: $store.layout.bayGroupCount, in: 1...20)
                Stepper("列数：\(store.layout.rowCount)",
                        value: $store.layout.rowCount, in: 1...41, step: 2)
                Stepper("舱面起始层：\(store.layout.deckStartTier)",
                        value: $store.layout.deckStartTier, in: 2...90, step: 2)
                Stepper("舱面层数：\(store.layout.deckTierCount)",
                        value: $store.layout.deckTierCount, in: 0...20)
                Stepper("舱内层数：\(store.layout.holdTierCount)",
                        value: $store.layout.holdTierCount, in: 1...20)
                Toggle("显示舱内部分", isOn: $store.layout.showsHoldTiers)
            }

            Section {
                TextField("如 50, 54, 06", text: $specialBayText)
                    .keyboardType(.numbersAndPunctuation)
                    .autocorrectionDisabled()
                    .onSubmit { applySpecialBays() }
            } header: {
                Text("特殊 Bay")
            } footer: {
                Text("输入仅能装 40 尺箱的贝位编号，多个用逗号分隔（如 50 表示 Bay50 无 49/51），平面图仅显示该 40 尺贝位。")
            }

            Section("通用设置") {
                Toggle("显示空Bay", isOn: $store.layout.showsEmptyGroups)
            }

            Section("编号规则") {
                Text("贝位：01/02/03 为一组，统称 Bay02（下一组 05/06/07 统称 Bay06），04 的倍数为过道。")
                Text("列：中间 00 列，左舷双数（02、04…），右舷单数（01、03…），由内向外增大。")
                Text("层：舱内从 02 起、舱面从 \(store.layout.deckStartTier) 起，均按偶数编号。")
                Text("40 尺箱记录在后一Bay：平面图中显示在 03 Bay，并在 01 Bay对应位置画 X。")
            }
        }
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            specialBayText = store.layout.specialBays.sorted().map(String.init).joined(separator: ", ")
        }
        .onDisappear {
            applySpecialBays()
        }
    }

    private func applySpecialBays() {
        // M7：与 ShipLayout.normalized 保持同一过滤规则（40 尺编号、且在船型范围内）
        let maxBay40 = store.layout.bayGroupCount * 4 - 2
        let bays = specialBayText
            .split(whereSeparator: { $0 == "," || $0 == "，" || $0.isWhitespace })
            .compactMap { Int($0) }
            .filter { $0 % 4 == 2 && $0 >= 2 && $0 <= maxBay40 }
        store.updateSpecialBays(Set(bays))
    }
}

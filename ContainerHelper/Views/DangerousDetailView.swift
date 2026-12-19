//
//  DangerousDetailView.swift
//  ContainerHelper
//
//  危险品箱详情页：复用冷箱详情的舱位展示格式（大号位置 + 位置缩略图），
//  下方显示危险品性质（UN NO./IMO CLASS 与 装港 / 卸港）。危险品为只读，不可修改。
//

import SwiftUI

struct DangerousDetailView: View {
    let container: DangerousContainer

    var body: some View {
        List {
            Section {
                ContainerHeader(position: container.position, containerNumber: container.containerNumber)
            }

            Section("位置") {
                InfoRow(label: "Bay", value: container.bay)
                InfoRow(label: "Row", value: container.row)
                InfoRow(label: "Tier", value: container.tier)
                InfoRow(label: "位置", value: container.position)
                PositionThumbnail(bay: container.bay, row: container.row, tier: container.tier,
                                  highlightColor: .red)
            }

            Section("危险品信息") {
                InfoRow(label: "UN NO./IMO CLASS", value: container.unNoImoClass)
                InfoRow(label: "装港 / 卸港", value: container.loadUnloadPort)
            }
        }
        .navigationTitle(container.containerNumber)
        .navigationBarTitleDisplayMode(.inline)
    }
}

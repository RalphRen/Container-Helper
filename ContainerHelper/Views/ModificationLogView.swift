//
//  ModificationLogView.swift
//  ContainerHelper
//
//  修改记录页：展示所有对冷箱详细数据的手动修改记录（含日期时间）。
//  仅可通过右上角“清空”按钮一键清空。
//

import SwiftUI

struct ModificationLogView: View {
    @Environment(ReeferStore.self) private var store
    @State private var isShowingClearConfirm = false

    var body: some View {
        List {
            if store.modificationLog.isEmpty {
                ContentUnavailableView(
                    "暂无修改记录",
                    systemImage: "clock",
                    description: Text("对冷箱温度、位置的修改会记录在这里。")
                )
            } else {
                ForEach(store.modificationLog) { record in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(record.containerNumber)
                                .font(.subheadline.weight(.semibold).monospaced())
                            Spacer()
                            Text(record.date.formatted(date: .numeric, time: .standard))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Text(record.detail)
                            .font(.caption)
                            .foregroundStyle(.primary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle("修改记录")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("清空") {
                    isShowingClearConfirm = true
                }
                .disabled(store.modificationLog.isEmpty)
            }
        }
        .alert("清空全部修改记录？", isPresented: $isShowingClearConfirm) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) {
                store.clearModificationLog()
            }
        } message: {
            Text("此操作不可撤销。")
        }
    }
}

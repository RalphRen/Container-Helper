//
//  ContainerHeader.swift
//  ContainerHelper
//
//  冷箱/危险品详情页共享的头部组件：位置大标题 + 箱号副标题。
//

import SwiftUI

struct ContainerHeader: View {
    let position: String
    let containerNumber: String

    var body: some View {
        VStack(spacing: 8) {
            Text(position)
                .font(.system(size: 36, weight: .bold, design: .monospaced))
            Text(containerNumber)
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

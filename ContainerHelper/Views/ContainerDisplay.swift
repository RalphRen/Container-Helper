//
//  ContainerDisplay.swift
//  ContainerHelper
//
//  尺寸 → 显示颜色映射（SwiftUI）。45 尺复用 40 尺紫色，未知为灰色。
//

import SwiftUI

extension ContainerSize {
    /// 尺寸填充色：20 蓝、40 紫、45 紫（复用 40）、未知灰
    var color: Color {
        switch self {
        case .twentyFoot: return .blue
        case .fortyFoot, .fortyFiveFoot: return .purple
        case .unknown: return .gray
        }
    }
}
//
//  ReeferContainer.swift
//  ContainerHelper
//
//  冷藏箱数据模型。
//  信息只需：箱号、位置（贝位/列位/层位）、温度、通风情况。
//

import Foundation

/// 单个冷藏箱
struct ReeferContainer: PositionedContainer, Codable, Hashable, Sendable {
    /// 箱号（唯一标识）
    var containerNumber: String
    /// 贝位（bay），2 位，如 "05"
    var bay: String
    /// 列位（row），2 位：中间 "00"，左舷双数、右舷单数
    var row: String
    /// 层位（tier），2 位，如 "08"
    var tier: String
    /// 温度（°C）
    var temperature: Double?
    /// 通风情况（如有）
    var ventilation: String?

    init(
        containerNumber: String,
        bay: String,
        row: String,
        tier: String,
        temperature: Double? = nil,
        ventilation: String? = nil
    ) {
        self.containerNumber = containerNumber
        self.bay = bay
        self.row = row
        self.tier = tier
        self.temperature = temperature
        self.ventilation = ventilation
    }

    /// 列表显示：nil/空 → nil（不显示）；"关" → "关"；其它非空 → "开"
    var ventilationListText: String? {
        guard let v = ventilation, !v.isEmpty else { return nil }
        return v == "关" ? "关" : "开"
    }

    /// 详情显示：nil/空 → "无"；其它 → 原值（含 "关"）
    var ventilationDetailText: String {
        guard let v = ventilation, !v.isEmpty else { return "无" }
        return v
    }
}

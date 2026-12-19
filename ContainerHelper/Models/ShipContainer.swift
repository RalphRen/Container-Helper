//
//  ShipContainer.swift
//  ContainerHelper
//
//  全船集装箱数据模型（BAPLIE 导入）。
//  与冷箱/危险品模型相互独立，用于展示全船所有集装箱（含干箱）。
//

import Foundation

/// 单个集装箱（全船总览，可同时是冷箱或危险品）
struct ShipContainer: PositionedContainer, Codable, Hashable, Sendable {
    /// 箱号（唯一标识）
    var containerNumber: String
    /// 贝位（bay），2 位，如 "07"
    var bay: String
    /// 列位（row），2 位
    var row: String
    /// 层位（tier），2 位
    var tier: String
    /// ISO 尺寸类型码，如 "45R1"
    var isoType: String
    /// 装港
    var pol: String
    /// 卸港
    var pod: String
    /// 冷箱设定温度（°C）；非冷箱为 nil
    var temperature: Double?
    /// UN 编号 / IMO 类别，如 "UN 1751 / 8"
    var unNoImoClass: String

    init(
        containerNumber: String,
        bay: String,
        row: String,
        tier: String,
        isoType: String = "",
        pol: String = "",
        pod: String = "",
        temperature: Double? = nil,
        unNoImoClass: String = ""
    ) {
        self.containerNumber = containerNumber
        self.bay = bay
        self.row = row
        self.tier = tier
        self.isoType = isoType
        self.pol = pol
        self.pod = pod
        self.temperature = temperature
        self.unNoImoClass = unNoImoClass
    }

    /// 尺寸代码：20 / 40 / 45，由 ISO 类型首位推导；识别不出时为空
    var sizeCode: String {
        switch isoType.first {
        case "2": return "20"
        case "4": return "40"
        case "L", "l": return "45"
        default: return ""
        }
    }

    /// 是否冷箱：有设定温度，或 ISO 类型第 3 位为 R（冷藏）
    var isReefer: Bool {
        if temperature != nil { return true }
        guard isoType.count >= 3 else { return false }
        let typeCode = isoType[isoType.index(isoType.startIndex, offsetBy: 2)]
        return typeCode == "R" || typeCode == "r"
    }

    /// 是否危险品：存在 UN / IMO 信息
    var isDangerous: Bool { !unNoImoClass.isEmpty }
}

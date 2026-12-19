//
//  DangerousContainer.swift
//  ContainerHelper
//
//  危险品箱数据模型。
//  信息只需：箱号、位置（贝位/列位/层位）、UN 编号/IMO 类别、装港/卸港。
//  与冷箱（ReeferContainer）相互独立，不参与冷箱的 20/40 尺统计，也不区分大小箱。
//

import Foundation

/// 单个危险品箱
struct DangerousContainer: PositionedContainer, Codable, Hashable, Sendable {
    /// 箱号（唯一标识）
    var containerNumber: String
    /// 贝位（bay），2 位，如 "02"
    var bay: String
    /// 列位（row），2 位
    var row: String
    /// 层位（tier），2 位
    var tier: String
    /// UN NO./IMO CLASS，如 "1751 / 6.1 ( 8 )"
    var unNoImoClass: String
    /// 装港 / 卸港，如 "SIN / MEL"
    var loadUnloadPort: String

    init(
        containerNumber: String,
        bay: String,
        row: String,
        tier: String,
        unNoImoClass: String = "",
        loadUnloadPort: String = ""
    ) {
        self.containerNumber = containerNumber
        self.bay = bay
        self.row = row
        self.tier = tier
        self.unNoImoClass = unNoImoClass
        self.loadUnloadPort = loadUnloadPort
    }
}

//
//  ModificationRecord.swift
//  ContainerHelper
//
//  冷箱详细数据的手动修改记录。
//

import Foundation

struct ModificationRecord: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    /// 修改日期时间
    var date: Date = Date()
    /// 箱号
    var containerNumber: String = ""
    /// 变更内容摘要（如 "温度 -18.0 → -20.0"）
    var detail: String = ""
}

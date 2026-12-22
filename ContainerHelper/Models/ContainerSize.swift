//
//  ContainerSize.swift
//  ContainerHelper
//
//  容器尺寸（20 / 40 / 45 尺）统一判定：
//  全船侧按 ISO 类型码推导，特殊箱侧无 ISO 时按贝位奇偶兜底。
//

import Foundation

/// 容器长度尺寸分类
enum ContainerSize: Equatable {
    case twentyFoot
    case fortyFoot
    case fortyFiveFoot
    case unknown

    /// 由 ISO 6346 尺寸类型码首字符推导：2→20、4→40、L→45；识别不出返回 nil。
    static func fromISO(_ isoType: String) -> ContainerSize? {
        switch isoType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().first {
        case "2": return .twentyFoot
        case "4": return .fortyFoot
        case "L": return .fortyFiveFoot
        default: return nil
        }
    }

    /// 由贝位奇偶兜底：%4 为 1/3→20、2→40；0/过道/非数字→unknown。
    static func fromBay(_ bay: String) -> ContainerSize {
        guard let n = Int(bay), n > 0 else { return .unknown }
        switch n % 4 {
        case 1, 3: return .twentyFoot
        case 2: return .fortyFoot
        default: return .unknown
        }
    }

    /// 统一判定：ISO 有效优先；ISO 缺失用 Bay 兜底；ISO 存在但无法识别 → unknown。
    static func resolve(isoType: String?, bay: String) -> ContainerSize {
        guard let iso = isoType?.trimmingCharacters(in: .whitespacesAndNewlines), !iso.isEmpty else {
            return fromBay(bay)
        }
        return fromISO(iso) ?? .unknown
    }

    /// 标签文字（尺寸徽章 / 列表显示用）
    var label: String {
        switch self {
        case .twentyFoot: return "20 尺"
        case .fortyFoot: return "40 尺"
        case .fortyFiveFoot: return "45 尺"
        case .unknown: return "未知"
        }
    }
}
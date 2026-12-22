//
//  StowagePosition.swift
//  ContainerHelper
//
//  舱位位置值类型（L6）：统一“贝位+列位+层位”的格式化、比较与解析，
//  避免各处以任意拼接字符串表达位置、无法集中校验合法性。
//

import Foundation

/// 舱位位置（贝位 bay + 列位 row + 层位 tier），如 05/12/08。
/// 贝位支持 1–3 位（如 "05"、"101"），归一化后最少 2 位、无前导零，
/// 因此 2 位贝位的存储与显示完全不变，3 位贝位原样保留。
struct StowagePosition: Codable, Hashable, Comparable, Sendable {
    /// 贝位（bay），最少 2 位、无前导零，如 "05"、"101"
    var bay: String
    /// 列位（row），2 位
    var row: String
    /// 层位（tier），2 位
    var tier: String

    /// 位置字符串：bay + row + tier（2 位贝位为 6 字符，3 位贝位为 7 字符）
    var string: String { bay + row + tier }

    /// 内部用：以已校验/已归一化分量构造并归一化（非失败），用于构造索引键等。
    init(bay: String, row: String, tier: String) {
        self.bay = Self.normalize(bay)
        self.row = Self.normalize(row)
        self.tier = Self.normalize(tier)
    }

    /// 唯一严格入口：trim → isValid → 归一化；任一分量非法返回 nil。
    /// 所有导入与手动修改都必须经由此处校验，避免非法位置被静默补零或写入。
    init?(validatingBay bay: String, row: String, tier: String) {
        let b = bay.trimmingCharacters(in: .whitespacesAndNewlines)
        let r = row.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = tier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isValid(bay: b, row: r, tier: t) else { return nil }
        self.bay = Self.normalize(b)
        self.row = Self.normalize(r)
        self.tier = Self.normalize(t)
    }

    /// 从 5–7 位纯数字字符串解析：
    /// - 5 位 = 1 位 Bay + 2 位 Row + 2 位 Tier（如 "51208"）
    /// - 6 位 = 2 位 Bay + 2 位 Row + 2 位 Tier（如 "051208"）
    /// - 7 位 = 3 位 Bay + 2 位 Row + 2 位 Tier（如 "1010208"）
    /// 非法输入返回 nil。
    init?(parsing text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (5...7).contains(trimmed.count) else { return nil }
        let padded = String(repeating: "0", count: 7 - trimmed.count) + trimmed
        self.init(validatingBay: String(padded.prefix(3)),
                  row: String(padded.dropFirst(3).prefix(2)),
                  tier: String(padded.dropFirst(5).prefix(2)))
    }

    static func < (lhs: StowagePosition, rhs: StowagePosition) -> Bool {
        lhs.string < rhs.string
    }

    // MARK: 严格位置校验（N2：唯一规则真源，导入/解析/手动修改共用）

    /// bay/row/tier 合法性：
    /// - bay：1–3 位纯 ASCII 数字，数值 1…999（拒绝 0）
    /// - row：1–2 位纯 ASCII 数字，数值需落在 0…40（即 00–40）
    /// - tier：1–2 位纯 ASCII 数字，不设数值区间
    static func isValid(bay: String, row: String, tier: String) -> Bool {
        isValidComponent(bay, maxDigits: 3, range: 1...999)
            && isValidComponent(row, maxDigits: 2, range: 0...40)
            && isValidComponent(tier, maxDigits: 2)
    }

    /// 分量是否纯 ASCII 数字（0–9）、非空、位数 ≤ maxDigits，且数值落在 range 内（若提供）
    private static func isValidComponent(_ raw: String, maxDigits: Int, range: ClosedRange<Int>? = nil) -> Bool {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, s.count <= maxDigits,
              s.unicodeScalars.allSatisfy({ (0x30...0x39).contains($0.value) }) else { return false }
        if let range {
            guard let value = Int(s), range.contains(value) else { return false }
        }
        return true
    }

    /// 归一化：纯 ASCII 数字则去前导零并按最少 2 位补零（%02d 为最小宽度，3 位自然保留）；
    /// 否则返回去首尾空白后的原值（仅内部兜底，严格入口不会传入此类值）。
    private static func normalize(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty,
              t.unicodeScalars.allSatisfy({ (0x30...0x39).contains($0.value) }),
              let value = Int(t) else { return t }
        return String(format: "%02d", value)
    }
}

// MARK: - 容器模型共享协议（R2）

/// 具有舱位位置的容器模型共享协议：集中提供 id / stowagePosition / position 的默认实现
protocol PositionedContainer: Identifiable {
    var containerNumber: String { get }
    var bay: String { get }
    var row: String { get }
    var tier: String { get }
}

extension PositionedContainer {
    var id: String { containerNumber }
    var stowagePosition: StowagePosition { StowagePosition(bay: bay, row: row, tier: tier) }
    var position: String { stowagePosition.string }
}
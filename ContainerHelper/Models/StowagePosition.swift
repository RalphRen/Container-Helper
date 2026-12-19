//
//  StowagePosition.swift
//  ContainerHelper
//
//  舱位位置值类型（L6）：统一“贝位+列位+层位”的格式化、比较与解析，
//  避免各处以任意拼接字符串表达位置、无法集中校验合法性。
//

import Foundation

/// 舱位位置（贝位 bay + 列位 row + 层位 tier），如 05/12/08。
struct StowagePosition: Codable, Hashable, Comparable, Sendable {
    /// 贝位（bay），2 位，如 "05"
    var bay: String
    /// 列位（row），2 位
    var row: String
    /// 层位（tier），2 位
    var tier: String

    /// 6 位字符串，如 "051208"
    var string: String { bay + row + tier }

    /// 以任意 1–2 位字段构造，自动补零
    init(bay: String, row: String, tier: String) {
        self.bay = Self.pad2(bay)
        self.row = Self.pad2(row)
        self.tier = Self.pad2(tier)
    }

    /// 从 5–6 位纯数字字符串解析（如 "051208"、"51208"）；非法输入返回 nil。
    /// 集中统一了此前分散在三处导入器中的位置解析与校验逻辑。
    init?(parsing text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.allSatisfy({ $0.isNumber }),
              (5...6).contains(trimmed.count) else { return nil }
        let padded = String(repeating: "0", count: 6 - trimmed.count) + trimmed
        self.init(bay: String(padded.prefix(2)),
                  row: String(padded.dropFirst(2).prefix(2)),
                  tier: String(padded.dropFirst(4).prefix(2)))
    }

    static func < (lhs: StowagePosition, rhs: StowagePosition) -> Bool {
        lhs.string < rhs.string
    }

    // MARK: 严格位置校验（N2：导入/解析入口拒绝非法位置）

    /// bay/row/tier 合法性：
    /// - bay：允许 1–3 位纯 ASCII 数字，不设数值区间
    /// - row：数值需落在 0…40（即 00–40）
    /// - tier：暂不设数值区间，仅要求纯 ASCII 数字（≤2 位）
    static func isValid(bay: String, row: String, tier: String) -> Bool {
        isValidComponent(bay, maxDigits: 3)
            && isValidComponent(row, in: 0...40)
            && isValidComponent(tier, maxDigits: 2)
    }

    /// 分量是否纯 ASCII 数字（0–9），非空且不超过 maxDigits 位
    private static func isValidComponent(_ s: String, maxDigits: Int) -> Bool {
        guard !s.isEmpty, s.count <= maxDigits else { return false }
        return s.unicodeScalars.allSatisfy { (0x30...0x39).contains($0.value) }
    }

    /// 分量是否纯 ASCII 数字且数值落在 range 内
    private static func isValidComponent(_ s: String, in range: ClosedRange<Int>) -> Bool {
        guard !s.isEmpty, s.unicodeScalars.allSatisfy({ (0x30...0x39).contains($0.value) }),
              let value = Int(s) else { return false }
        return range.contains(value)
    }

    private static func pad2(_ s: String) -> String {
        String(format: "%02d", Int(s.filter { $0.isNumber }) ?? 0)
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

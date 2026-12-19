//
//  ShipLayout.swift
//  ContainerHelper
//
//  船型尺寸与编号规则（在“设置”页指定）。
//
//  贝位：01、02、03 为一组，统称 Bay02（按 40 尺贝位命名），
//        下一组为 05/06/07（统称 Bay06），04 及 4 的倍数为过道，无货物。
//  列（Row）：中间 00 列，左舷双数（02、04…），右舷单数（01、03…），由内向外增大。
//  层（Tier）：舱内从 02 起、舱面从 82 起（可在设置中改），均按偶数编号。
//  特殊 Bay：部分贝位组只有 40 尺大箱位，无前后两个 20 尺小 Bay（如 Bay50 无 49/51）。
//

import Foundation

/// 一个贝位组合：01 / 02(40尺) / 03，统称 Bay02（按 40 尺贝位命名）
struct BayGroup: Identifiable, Hashable {
    /// 第几组，从 1 开始（第 1 组 = 01/02/03，第 2 组 = 05/06/07 …）
    let index: Int
    var id: Int { index }

    /// 20 尺贝位 A（如 01）
    var twentyFootBayA: String { String(format: "%02d", index * 4 - 3) }
    /// 40 尺贝位（如 02）
    var fortyFootBay: String { String(format: "%02d", index * 4 - 2) }
    /// 20 尺贝位 B（如 03）
    var twentyFootBayB: String { String(format: "%02d", index * 4 - 1) }

    /// 统称（如 Bay02、Bay06、Bay10）
    var displayName: String { "Bay\(fortyFootBay)" }

    /// R4：是否属于本组的贝位编号（20 尺 A/B 或 40 尺）
    func contains(bay: String) -> Bool {
        bay == twentyFootBayA || bay == fortyFootBay || bay == twentyFootBayB
    }

    init(index: Int) {
        self.index = index
    }
}

struct ShipLayout: Codable, Equatable {
    /// 贝位组数（每组统称 Bay02/Bay06…）
    var bayGroupCount: Int = 16
    /// 列数（Row，跨船宽，奇数，含中间 00 列）
    var rowCount: Int = 13
    /// 舱内层数（从 02 起，偶数）
    var holdTierCount: Int = 8
    /// 舱面起始层（默认 82，偶数）
    var deckStartTier: Int = 82
    /// 舱面层数（偶数）
    var deckTierCount: Int = 6
    /// 是否显示舱内（部分船型舱内不装冷箱，关闭后平面图隐藏舱内）
    var showsHoldTiers: Bool = true
    /// 特殊贝位编号（仅 40 尺，无前后 20 尺小 Bay），存 40 尺贝位编号，如 50
    var specialBays: Set<Int> = []
    /// 是否在主界面显示无箱的 Bay 组
    var showsEmptyGroups: Bool = true

    enum CodingKeys: String, CodingKey {
        case bayGroupCount, rowCount, holdTierCount, deckStartTier, deckTierCount, showsHoldTiers, specialBays, showsEmptyGroups = "showEmptyGroups"
    }

    init() {}

    /// 自定义解码：兼容旧版本持久化数据（缺少 specialBays 字段时回退为空集）。
    /// M6：解码后统一归一化，防止旧版/损坏数据触发派生属性越界。
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        var decoded = ShipLayout()
        decoded.bayGroupCount = try c.decodeIfPresent(Int.self, forKey: .bayGroupCount) ?? 3
        decoded.rowCount = try c.decodeIfPresent(Int.self, forKey: .rowCount) ?? 15
        decoded.holdTierCount = try c.decodeIfPresent(Int.self, forKey: .holdTierCount) ?? 8
        decoded.deckStartTier = try c.decodeIfPresent(Int.self, forKey: .deckStartTier) ?? 82
        decoded.deckTierCount = try c.decodeIfPresent(Int.self, forKey: .deckTierCount) ?? 4
        decoded.showsHoldTiers = try c.decodeIfPresent(Bool.self, forKey: .showsHoldTiers) ?? true
        decoded.specialBays = try c.decodeIfPresent(Set<Int>.self, forKey: .specialBays) ?? []
        decoded.showsEmptyGroups = try c.decodeIfPresent(Bool.self, forKey: .showsEmptyGroups) ?? true
        self = decoded.normalized
    }

    /// 归一化：夹紧取值范围，保证列数为奇数、舱面起始层为偶数，并清理越界特殊组
    var normalized: ShipLayout {
        var c = self
        c.bayGroupCount = min(max(c.bayGroupCount, 1), 20)
        var rc = min(max(c.rowCount, 1), 41)
        if rc.isMultiple(of: 2) { rc += 1 }
        c.rowCount = rc
        c.holdTierCount = min(max(c.holdTierCount, 1), 20)
        c.deckStartTier = min(max(c.deckStartTier, 2), 90)
        if !c.deckStartTier.isMultiple(of: 2) { c.deckStartTier += 1 }
        c.deckTierCount = min(max(c.deckTierCount, 0), 20)
        let maxBay40 = c.bayGroupCount * 4 - 2
        c.specialBays = Set(c.specialBays.filter { $0 % 4 == 2 && $0 >= 2 && $0 <= maxBay40 })
        return c
    }

    /// 贝位组列表（M6：对非法值安全，返回空数组而非崩溃）
    var bayGroups: [BayGroup] {
        (0..<max(bayGroupCount, 0)).map { BayGroup(index: $0 + 1) }
    }

    /// 列列表（从左到右）：左侧双数由大到小 → 00 → 右侧单数由小到大
    var rowNumbers: [String] {
        let maxRow = rowCount - 1
        let evens = stride(from: 2, through: maxRow, by: 2)
            .reversed()
            .map { String(format: "%02d", $0) }
        let odds = stride(from: 1, through: maxRow, by: 2)
            .map { String(format: "%02d", $0) }
        return evens + ["00"] + odds
    }

    /// 舱内层（从上到下）：… 04, 02（M6：对非法值安全）
    var holdTierNumbers: [String] {
        (0..<max(holdTierCount, 0)).reversed().map { String(format: "%02d", ($0 + 1) * 2) }
    }

    /// 舱面层（从上到下）：… deckStartTier+2, deckStartTier（M6：对非法值安全）
    var deckTierNumbers: [String] {
        (0..<max(deckTierCount, 0)).reversed().map { String(format: "%02d", deckStartTier + $0 * 2) }
    }

    /// 容器尺寸分类（M9）：显式区分 20 尺 / 40 尺 / 无效，
    /// 避免把 00、过道贝位（4 的倍数）或解析错误位置统计成 20 尺箱。
    enum ContainerSize: Equatable {
        case twentyFoot
        case fortyFoot
        case invalid
    }

    func containerSize(bay: String) -> ContainerSize {
        guard let n = Int(bay), n > 0 else { return .invalid }
        switch n % 4 {
        case 1, 3: return .twentyFoot
        case 2: return .fortyFoot
        default: return .invalid
        }
    }

    /// 是否为 40 尺贝位（02、06、10…）
    func isFortyFoot(bay: String) -> Bool {
        containerSize(bay: bay) == .fortyFoot
    }

    /// 是否为舱面层（tier >= 舱面起始层）
    func isDeck(tier: String) -> Bool {
        (Int(tier) ?? 0) >= deckStartTier
    }

    /// 是否为特殊贝位组（仅 40 尺，无前后 20 尺小 Bay）
    func isSpecial(_ group: BayGroup) -> Bool {
        specialBays.contains(Int(group.fortyFootBay) ?? -1)
    }

    /// 根据贝位编号求其所属贝位组序号（01/02/03 → 1，05/06/07 → 2 …）
    func groupIndex(forBay bay: String) -> Int {
        ((Int(bay) ?? 0) + 3) / 4
    }
}

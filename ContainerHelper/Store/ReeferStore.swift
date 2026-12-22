//
//  ReeferStore.swift
//  ContainerHelper
//
//  冷藏箱数据仓库：加载/持久化数据、按贝位组/舱位定位，并记录手动修改日志。
//  数据来源优先级：已保存的数据 → 空数据（示例数据需显式载入）。
//

import Foundation
import Observation

// MARK: - 全船筛选条件

/// 全船集装箱筛选条件（非持久化，每次启动重置为默认“筛选当前港”）
struct ShipFilter: Hashable {
    /// 选中装港（POL）；nil = 全部。默认由 store 设为离港地（筛选当前港）
    var selectedPOL: String? = nil
    /// 选中卸港（POD）；nil = 全部
    var selectedPOD: String? = nil
    /// 仅显示冷箱
    var isReeferOnly: Bool = false
    /// 仅显示危险品
    var isDangerousOnly: Bool = false
}

@Observable
final class ReeferStore {
    /// 船型尺寸（舱位平面图范围），变更后自动持久化
    var layout: ShipLayout {
        didSet {
            persistState()
            rebuildShipDerivedState()
        }
    }
    /// 冷箱列表（可被手动修改）
    private(set) var containers: [ReeferContainer] = []
    /// 危险品箱列表（独立附加，不参与冷箱统计）
    private(set) var dangerousContainers: [DangerousContainer] = []
    /// 全船集装箱列表（BAPLIE 导入，独立于冷箱/危险品）
    private(set) var shipContainers: [ShipContainer] = []
    /// 手动修改记录（最新在前）
    private(set) var modificationLog: [ModificationRecord] = []

    /// 冷箱是否为示例数据（仅显式“载入示例数据”后为 true；任何真实导入后为 false）
    private(set) var isSampleData: Bool = false

    /// M11：按“舱位位置”索引（数据变化时重建），供网格单元格 O(1) 查询
    private(set) var reeferByPosition: [String: ReeferContainer] = [:]
    private(set) var dangerousByPosition: [String: DangerousContainer] = [:]
    /// 全船舱位索引（O(1) 查询，供全船网格/缩略图）
    private(set) var shipContainerByPosition: [String: ShipContainer] = [:]
    /// 全船派生布局缓存（仅在导入或舱盖阈值变化时重建）
    private(set) var shipOverview: ShipOverviewLayout = .empty
    /// 全船集装箱离港地（BAPLIE 报文头 LOC+5）
    private(set) var shipDeparturePort: String = ""
    /// 全船筛选条件（非持久化，每次启动重置为“筛选当前港”）
    var shipFilter = ShipFilter() {
        didSet {
            rebuildShipDerivedState()
        }
    }

    /// 持久化存储（可注入独立 suite 供测试隔离）
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // M10：优先读取单一状态快照（原子、单键）
        if let data = defaults.data(forKey: Keys.state),
           let state = try? JSONDecoder().decode(PersistedState.self, from: data) {
            layout = state.layout.normalized
            // 旧持久化数据兜底：按箱号/舱位去重，避免 SwiftUI ForEach 的 id 冲突
            containers = Self.dedupe(state.containers, number: { $0.containerNumber }, position: { $0.position }).kept
            dangerousContainers = Self.dedupe(state.dangerousContainers, number: { $0.containerNumber }, position: { $0.position }).kept
            shipContainers = Self.dedupe(state.shipContainers, number: { $0.containerNumber }, position: { $0.position }).kept
            shipDeparturePort = state.shipDeparturePort
            modificationLog = state.modificationLog
            // 迁移推断：旧快照无 isSampleData 字段时，若冷箱仍为未改动的内置示例且无修改记录，视为示例数据
            isSampleData = state.isSampleData ?? (containers == Self.sampleData && state.modificationLog.isEmpty)
        } else {
            // 兼容旧版本：从独立键加载后立即迁移为快照
            if let data = defaults.data(forKey: Keys.layout),
               let saved = try? JSONDecoder().decode(ShipLayout.self, from: data) {
                layout = saved.normalized
            } else {
                layout = ShipLayout()
            }
            loadContainers()
            loadDangerousContainers()
            loadModificationLog()
            // 旧键数据兜底去重，避免 SwiftUI ForEach 的 id 冲突
            containers = Self.dedupe(containers, number: { $0.containerNumber }, position: { $0.position }).kept
            dangerousContainers = Self.dedupe(dangerousContainers, number: { $0.containerNumber }, position: { $0.position }).kept
            isSampleData = false
            persistState()
        }
        // 非持久化筛选：每次启动默认“筛选当前港”（离港地不在 POL 选项中则回退“全部”）
        shipFilter = defaultShipFilter()
        rebuildIndexes()
    }

    // MARK: - 汇总

    var groups: [BayGroup] { layout.bayGroups }
    var totalContainerCount: Int { containers.count }
    var twentyFootCount: Int { containers.filter { layout.containerSize(bay: $0.bay) == .twentyFoot }.count }
    var fortyFootCount: Int { containers.filter { layout.containerSize(bay: $0.bay) == .fortyFoot }.count }

    /// 特殊箱是否为空（冷箱与危险品均无数据），用于展示空态
    var isSpecialCargoEmpty: Bool { containers.isEmpty && dangerousContainers.isEmpty }

    /// 当前冷箱是否为示例数据（用于界面标注“示例数据”）
    var isShowingSampleData: Bool { isSampleData }

    /// 是否已导入危险品数据（决定是否启用危险品相关界面）
    var hasDangerousCargo: Bool { !dangerousContainers.isEmpty }
    var dangerousContainerCount: Int { dangerousContainers.count }

    /// 是否已导入全船集装箱数据（BAPLIE）
    var hasShipContainers: Bool { !shipContainers.isEmpty }
    /// 是否可开启「本港装货」过滤（存在离港地）
    var hasDeparturePort: Bool { !shipDeparturePort.isEmpty }
    var shipContainerCount: Int { visibleShipContainers.count }

    /// 全船冷箱数（含同时为危险品的箱）
    var shipReeferCount: Int { visibleShipContainers.filter { $0.isReefer }.count }
    /// 全船危险品箱数（含同时为冷箱的箱）
    var shipDangerousCount: Int { visibleShipContainers.filter { $0.isDangerous }.count }

    /// 可见冷箱列表（排序待定，暂按舱位 position 升序）
    var shipReeferContainers: [ShipContainer] {
        visibleShipContainers.filter { $0.isReefer }.sorted { $0.stowagePosition < $1.stowagePosition }
    }

    /// 可见危险品列表（排序待定，暂按舱位 position 升序）
    var shipDangerousContainers: [ShipContainer] {
        visibleShipContainers.filter { $0.isDangerous }.sorted { $0.stowagePosition < $1.stowagePosition }
    }

    /// 全船装港（POL）选项（去重、升序，供筛选栏）
    var shipPOLOptions: [String] {
        var seen = Set<String>()
        return shipContainers.compactMap { container -> String? in
            let port = container.pol.trimmingCharacters(in: .whitespacesAndNewlines)
            return (!port.isEmpty && seen.insert(port).inserted) ? port : nil
        }.sorted()
    }

    /// 全船卸港（POD）选项（去重、升序，供筛选栏）
    var shipPODOptions: [String] {
        var seen = Set<String>()
        return shipContainers.compactMap { container -> String? in
            let port = container.pod.trimmingCharacters(in: .whitespacesAndNewlines)
            return (!port.isEmpty && seen.insert(port).inserted) ? port : nil
        }.sorted()
    }

    /// 默认筛选：离港地存在且出现在 POL 选项中时“筛选当前港”，否则回退“全部”
    func defaultShipFilter() -> ShipFilter {
        let port = shipDeparturePort.trimmingCharacters(in: .whitespacesAndNewlines)
        let pol = (!port.isEmpty && shipPOLOptions.contains(port)) ? port : nil
        return ShipFilter(selectedPOL: pol)
    }

    /// 应用全船筛选条件（POL/POD/冷箱/危险品）后的可见集装箱
    private var visibleShipContainers: [ShipContainer] {
        shipContainers.filter { container in
            if let pol = shipFilter.selectedPOL,
               container.pol.trimmingCharacters(in: .whitespacesAndNewlines) != pol {
                return false
            }
            if let pod = shipFilter.selectedPOD,
               container.pod.trimmingCharacters(in: .whitespacesAndNewlines) != pod {
                return false
            }
            if shipFilter.isReeferOnly || shipFilter.isDangerousOnly {
                let matches = (shipFilter.isReeferOnly && container.isReefer)
                    || (shipFilter.isDangerousOnly && container.isDangerous)
                if !matches { return false }
            }
            return true
        }
    }

    // MARK: - 查询

    /// M11：O(1) 索引查询（L6：键经 StowagePosition 归一化补零）
    func container(bay: String, row: String, tier: String) -> ReeferContainer? {
        reeferByPosition[StowagePosition(bay: bay, row: row, tier: tier).string]
    }

    func container(byNumber number: String) -> ReeferContainer? {
        containers.first { $0.containerNumber == number }
    }

    /// Row 在平面图上的从左到右顺序索引（左舷双数由大到小 → 00 → 右舷单数由小到大）
    private var rowOrderIndex: [String: Int] {
        Dictionary(uniqueKeysWithValues: layout.rowNumbers.enumerated().map { ($1, $0) })
    }

    /// R4：按贝位组过滤并按（bay, row, tier）排序的通用实现，冷箱与危险品共用
    private func sortedByPosition<T>(_ list: [T],
                                     in group: BayGroup,
                                     bay: (T) -> String,
                                     row: (T) -> String,
                                     tier: (T) -> String) -> [T] {
        let rowIndex = rowOrderIndex
        return list
            .filter { group.contains(bay: bay($0)) }
            .sorted { lhs, rhs in
                if bay(lhs) != bay(rhs) { return bay(lhs) < bay(rhs) }
                let lr = rowIndex[row(lhs)] ?? Int.max
                let rr = rowIndex[row(rhs)] ?? Int.max
                if lr != rr { return lr < rr }
                return tier(lhs) < tier(rhs)
            }
    }

    func containers(in group: BayGroup) -> [ReeferContainer] {
        // R4：共用通用分组过滤/排序
        sortedByPosition(containers, in: group, bay: { $0.bay }, row: { $0.row }, tier: { $0.tier })
    }

    func twentyFootCount(in group: BayGroup) -> Int {
        containers.filter { $0.bay == group.twentyFootBayA || $0.bay == group.twentyFootBayB }.count
    }

    func fortyFootCount(in group: BayGroup) -> Int {
        containers.filter { $0.bay == group.fortyFootBay }.count
    }

    func isFortyFoot(_ container: ReeferContainer) -> Bool {
        layout.isFortyFoot(bay: container.bay)
    }

    // MARK: - 索引维护（M11）

    /// 在 containers / dangerousContainers 变化后重建位置索引。
    /// 使用 uniquingKeysWith 兜底，避免重复位置导致崩溃。
    private func rebuildIndexes() {
        reeferByPosition = Dictionary(containers.map { ($0.stowagePosition.string, $0) },
                                      uniquingKeysWith: { first, _ in first })
        dangerousByPosition = Dictionary(dangerousContainers.map { ($0.stowagePosition.string, $0) },
                                         uniquingKeysWith: { first, _ in first })
        rebuildShipDerivedState()
    }

    // MARK: - 危险品查询

    /// M11：O(1) 索引查询（L6：键经 StowagePosition 归一化补零）
    func dangerousContainer(bay: String, row: String, tier: String) -> DangerousContainer? {
        dangerousByPosition[StowagePosition(bay: bay, row: row, tier: tier).string]
    }

    func dangerousContainers(in group: BayGroup) -> [DangerousContainer] {
        // R4：共用通用分组过滤/排序
        sortedByPosition(dangerousContainers, in: group, bay: { $0.bay }, row: { $0.row }, tier: { $0.tier })
    }

    /// 某贝位组的危险品箱总数（不区分 20/40 尺）
    func dangerousCount(in group: BayGroup) -> Int {
        dangerousContainers.filter { group.contains(bay: $0.bay) }.count
    }

    // MARK: - 全船查询（BAPLIE）

    func shipContainer(bay: String, row: String, tier: String) -> ShipContainer? {
        // N2：查询键统一走 StowagePosition 归一化，与 rebuildShipDerivedState 的索引键保持一致
        shipContainerByPosition[StowagePosition(bay: bay, row: row, tier: tier).string]
    }

    func shipContainers(in group: BayGroup) -> [ShipContainer] {
        // R4：共用通用分组过滤/排序
        sortedByPosition(visibleShipContainers, in: group, bay: { $0.bay }, row: { $0.row }, tier: { $0.tier })
    }

    /// 单个贝位网格的舱面/舱内计数：按该网格实际渲染的箱统计。
    /// showsFortyAsX = true（20 尺 A Bay）只算本 Bay；false（B Bay/特殊组）另计入 40 尺 Bay 的箱。
    func shipDeckHoldCount(bay: String, fortyFootBay: String, showsFortyAsX: Bool) -> (deck: Int, hold: Int) {
        let bays: Set<String> = showsFortyAsX ? [bay] : [bay, fortyFootBay]
        var deck = 0
        var hold = 0
        for container in visibleShipContainers where bays.contains(container.bay) {
            if layout.isDeck(tier: container.tier) { deck += 1 } else { hold += 1 }
        }
        return (deck, hold)
    }

    // MARK: - 全船数据派生布局（BAPLIE，缓存读取，仅读 deckStartTier）

    /// 全船贝位组列表（按数据中的贝位推导，升序；不读 bayGroupCount）
    var shipGroups: [BayGroup] { shipOverview.groups }

    /// 全船行列表（左→右）：偶数行补全连续降序 + 00 + 奇数行补全连续升序
    var shipRowNumbers: [String] { shipOverview.rowNumbers }

    /// 舱面层（数据中出现且 >= deckStartTier），降序，不补全连续
    var shipDeckTierNumbers: [String] { shipOverview.deckTierNumbers }

    /// 舱内层（数据中出现且 < deckStartTier），降序，不补全连续
    var shipHoldTierNumbers: [String] { shipOverview.holdTierNumbers }

    /// 是否特殊贝位组（仅 40 尺有箱、20 尺 A/B 均无箱）——从全船数据推导
    func isShipSpecial(_ group: BayGroup) -> Bool {
        shipOverview.specialGroupIndices.contains(group.index)
    }

    /// 从可见集装箱重建全船位置索引与派生布局（O(n)）。
    /// 在导入、本港装货开关、舱盖阈值变化时调用。
    private func rebuildShipDerivedState() {
        let visible = visibleShipContainers
        shipContainerByPosition = Dictionary(visible.map { ($0.stowagePosition.string, $0) },
                                             uniquingKeysWith: { first, _ in first })
        shipOverview = ShipOverviewLayout.build(from: visible,
                                                 groupIndex: { layout.groupIndex(forBay: $0) },
                                                 hatchTier: layout.deckStartTier)
    }

    // MARK: - 修改

    /// 更新某个冷箱的温度与舱位；如有变化则记录日志并持久化。
    /// S7：舱位与其它冷箱冲突时仅提示、不拒绝修改；箱号不存在或位置非法时拒绝更新。
    @discardableResult
    func updateContainer(number: String, bay: String, row: String, tier: String,
                         temperature: Double?) -> ContainerUpdateResult {
        guard let index = containers.firstIndex(where: { $0.containerNumber == number }) else {
            return .failed("未找到箱号 \(number)，更新已取消")
        }
        // N2：数据层统一严格校验并归一化，防止无效位置绕过 UI 写入
        guard let position = StowagePosition(validatingBay: bay, row: row, tier: tier) else {
            return .failed("位置无效：Bay \(bay) 列 \(row) 层 \(tier)")
        }
        let nb = position.bay
        let nr = position.row
        let nt = position.tier
        let old = containers[index]

        // S7：舱位冲突仅提示，不拒绝修改
        var warning: String?
        if old.bay != nb || old.row != nr || old.tier != nt {
            if let conflict = containers.first(where: {
                $0.containerNumber != number && $0.bay == nb && $0.row == nr && $0.tier == nt
            }) {
                warning = "舱位 \(nb)\(nr)\(nt) 已被箱号 \(conflict.containerNumber) 占用"
            }
        }

        var changes: [String] = []
        if old.bay != nb { changes.append("Bay \(old.bay) → \(nb)") }
        if old.row != nr { changes.append("列 \(old.row) → \(nr)") }
        if old.tier != nt { changes.append("层 \(old.tier) → \(nt)") }
        if old.temperature != temperature {
            changes.append("温度 \(Self.tempString(old.temperature)) → \(Self.tempString(temperature))")
        }
        guard !changes.isEmpty else { return .success }

        var updated = old
        updated.bay = nb
        updated.row = nr
        updated.tier = nt
        updated.temperature = temperature
        containers[index] = updated
        // 编辑任意冷箱即视为用户数据，退出演示态
        isSampleData = false
        rebuildIndexes()

        modificationLog.insert(
            ModificationRecord(containerNumber: number, detail: changes.joined(separator: "；")),
            at: 0
        )
        persistState()
        if let warning { return .successWithWarning(warning) }
        return .success
    }

    /// 一键清空全部修改记录
    func clearModificationLog() {
        modificationLog = []
        persistState()
    }

    /// 显式载入内置示例数据（仅用于演示），并清空危险品与修改记录。
    func loadSampleData() {
        containers = Self.sampleData
        dangerousContainers = []
        modificationLog = []
        isSampleData = true
        rebuildIndexes()
        persistState()
    }

    /// 清空特殊箱数据（冷箱 / 危险品 / 修改记录），保留全船 BAPLIE 数据。
    func clearSpecialCargoData() {
        containers = []
        dangerousContainers = []
        modificationLog = []
        isSampleData = false
        rebuildIndexes()
        persistState()
    }

    /// 导入冷箱数据：完全替换现有冷箱、清空危险品与修改记录，保留船型设置。
    /// S7：按箱号与舱位去重（保留首次出现），并返回导入统计。
    @discardableResult
    func importContainers(_ newContainers: [ReeferContainer]) -> ImportSummary {
        let (kept, summary) = Self.makeSummary(from: newContainers,
                                               number: { $0.containerNumber },
                                               position: { $0.position })
        containers = kept
        dangerousContainers = []
        modificationLog = []
        isSampleData = false
        rebuildIndexes()
        persistState()
        return summary
    }

    /// 导入全船冷箱数据：完全替换现有冷箱、清空危险品与修改记录，
    /// 并按数据扩展船型布局（贝位组数/列数/舱内层数/舱面层数），确保全部冷箱在平面图可见。
    @discardableResult
    func importFullShipReefers(_ newContainers: [ReeferContainer]) -> ImportSummary {
        var newLayout = layout

        // 贝位组数：覆盖最大贝位
        let maxGroup = newContainers.compactMap { layout.groupIndex(forBay: $0.bay) }.max() ?? layout.bayGroupCount
        newLayout.bayGroupCount = max(newLayout.bayGroupCount, maxGroup)

        // 列数：覆盖最大 row（rowCount 为奇数、含 00 列）
        if let maxRow = newContainers.compactMap({ Int($0.row) }).max(), maxRow > 0 {
            var needed = maxRow + 1
            if needed.isMultiple(of: 2) { needed += 1 }
            newLayout.rowCount = max(newLayout.rowCount, needed)
        }

        // 层数：舱内（< deckStartTier）/ 舱面（>= deckStartTier）分别覆盖最大 tier
        let tiers = newContainers.compactMap { Int($0.tier) }
        let deckStart = layout.deckStartTier
        let maxHoldTier = tiers.filter { $0 < deckStart }.max()
        let maxDeckTier = tiers.filter { $0 >= deckStart }.max()
        if let maxHoldTier, maxHoldTier > 0 {
            newLayout.holdTierCount = max(newLayout.holdTierCount, maxHoldTier / 2)
        }
        if let maxDeckTier {
            let neededDeck = (maxDeckTier - deckStart) / 2 + 1
            newLayout.deckTierCount = max(newLayout.deckTierCount, max(neededDeck, 0))
        }

        let normalized = newLayout.normalized
        if normalized != layout {
            layout = normalized
        }
        return importContainers(newContainers)
    }

    /// 将全船冷箱列表（ShipContainer）导入到特殊箱列表（冷箱），整体覆盖。
    /// 通风字段在 BAPLIE 中不存在，导入后为“无”。
    @discardableResult
    func importShipReefersToSpecialList(_ list: [ShipContainer]) -> ImportSummary {
        let reefers = list.map {
            ReeferContainer(containerNumber: $0.containerNumber, bay: $0.bay, row: $0.row,
                            tier: $0.tier, temperature: $0.temperature, ventilation: nil)
        }
        return importFullShipReefers(reefers)
    }

    /// 导入危险品数据：完全替换现有危险品列表；若当前为示例冷箱则一并清除（退出演示态）。
    /// S7：按箱号与舱位去重（保留首次出现），并返回导入统计。
    @discardableResult
    func importDangerousContainers(_ newContainers: [DangerousContainer]) -> ImportSummary {
        let (kept, summary) = Self.makeSummary(from: newContainers,
                                               number: { $0.containerNumber },
                                               position: { $0.position })
        dangerousContainers = kept
        // 导入真实危险品时退出演示态：若当前为示例冷箱，一并清除，避免示例与真实数据混存
        if isSampleData {
            containers = []
        }
        isSampleData = false
        rebuildIndexes()
        persistState()
        return summary
    }

    /// 导入 BAPLIE 全船集装箱数据：完全替换现有全船集装箱列表（不影响冷箱/危险品）。
    /// S7：按箱号与舱位去重（保留首次出现），并返回导入统计。
    @discardableResult
    func importBAPLIEContainers(_ newContainers: [ShipContainer], departurePort: String) -> ImportSummary {
        let (kept, summary) = Self.makeSummary(from: newContainers,
                                               number: { $0.containerNumber },
                                               position: { $0.position })
        shipContainers = kept
        shipDeparturePort = departurePort
        // 重新导入后筛选重置为“当前港”（离港地不在 POL 选项中则回退“全部”）
        shipFilter = defaultShipFilter()
        rebuildIndexes()
        persistState()
        return summary
    }

    // MARK: - 去重（S7）

    /// 按“唯一标识”与“位置”去重：保留首次出现，统计因重复被跳过的条数
    private static func dedupe<T>(_ list: [T],
                                  number: (T) -> String,
                                  position: (T) -> String)
        -> (kept: [T], dupNumbers: Int, dupPositions: Int) {
        var kept: [T] = []
        var seenNumbers = Set<String>()
        var seenPositions = Set<String>()
        var dupNumbers = 0
        var dupPositions = 0
        for item in list {
            let dupNumber = !seenNumbers.insert(number(item)).inserted
            let dupPosition = !seenPositions.insert(position(item)).inserted
            if dupNumber || dupPosition {
                if dupNumber { dupNumbers += 1 }
                if dupPosition { dupPositions += 1 }
            } else {
                kept.append(item)
            }
        }
        return (kept, dupNumbers, dupPositions)
    }

    /// R5：去重并构造导入统计，冷箱与危险品导入共用
    private static func makeSummary<T>(from list: [T],
                                       number: (T) -> String,
                                       position: (T) -> String)
        -> (kept: [T], summary: ImportSummary) {
        let deduped = dedupe(list, number: number, position: position)
        return (deduped.kept,
                ImportSummary(imported: deduped.kept.count,
                              duplicateNumbers: deduped.dupNumbers,
                              duplicatePositions: deduped.dupPositions))
    }

    /// 更新特殊贝位编号（仅 40 尺，无前后 20 尺小 Bay）
    /// M7：统一走归一化，过滤超出当前船型范围/非法的特殊 Bay
    func updateSpecialBays(_ bays: Set<Int>) {
        var newLayout = layout
        newLayout.specialBays = bays
        layout = newLayout.normalized
    }

    // MARK: - 加载与持久化

    func loadContainers() {
        if let data = defaults.data(forKey: Keys.containers),
           let decoded = try? JSONDecoder().decode([ReeferContainer].self, from: data) {
            containers = decoded
        } else {
            containers = []
        }
    }

    private func loadModificationLog() {
        if let data = defaults.data(forKey: Keys.modificationLog),
           let decoded = try? JSONDecoder().decode([ModificationRecord].self, from: data) {
            modificationLog = decoded
        } else {
            modificationLog = []
        }
    }

    private func loadDangerousContainers() {
        if let data = defaults.data(forKey: Keys.dangerousContainers),
           let decoded = try? JSONDecoder().decode([DangerousContainer].self, from: data) {
            dangerousContainers = decoded
        } else {
            dangerousContainers = []
        }
    }

    /// M10：全部状态编码为单一快照、单键原子写入，
    /// 避免多键连续写入中途崩溃造成数据不一致；编码失败输出日志。
    /// R13：无返回值，失败仅记录日志（调用方无需处理结果）
    private func persistState() {
        let state = PersistedState(containers: containers,
                                   dangerousContainers: dangerousContainers,
                                   shipContainers: shipContainers,
                                   shipDeparturePort: shipDeparturePort,
                                   modificationLog: modificationLog,
                                   layout: layout,
                                   isSampleData: isSampleData)
        guard let data = try? JSONEncoder().encode(state) else {
            print("⚠️ 持久化失败：状态编码错误")
            return
        }
        defaults.set(data, forKey: Keys.state)
    }

    private static func tempString(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.1f", value)
    }

    private enum Keys {
        /// M10：单一状态快照键
        static let state = "specialCargoState.v1"
        // 以下为旧版本独立键，仅用于首次启动时的数据迁移
        static let layout = "shipLayout"
        static let containers = "reeferContainers"
        static let dangerousContainers = "dangerousContainers"
        static let modificationLog = "modificationLog"
    }
}

// MARK: - 全船派生布局缓存

/// 从全船集装箱数据一次性推导的布局快照，避免在渲染热路径反复 O(n) 重算
struct ShipOverviewLayout {
    var groups: [BayGroup] = []
    var rowNumbers: [String] = []
    var deckTierNumbers: [String] = []
    var holdTierNumbers: [String] = []
    var specialGroupIndices: Set<Int> = []

    static let empty = ShipOverviewLayout()

    static func build(from containers: [ShipContainer],
                      groupIndex: (String) -> Int?,
                      hatchTier: Int) -> ShipOverviewLayout {
        var result = ShipOverviewLayout()

        let groupIndices = Set(containers.compactMap { groupIndex($0.bay) }).sorted()
        result.groups = groupIndices.map { BayGroup(index: $0) }

        let rows = containers.map { Int($0.row) ?? 0 }
        let maxEven = rows.filter { $0 > 0 && $0.isMultiple(of: 2) }.max() ?? 0
        let maxOdd = rows.filter { $0 > 0 && !$0.isMultiple(of: 2) }.max() ?? 0
        var rowNumbers = stride(from: maxEven, through: 2, by: -2).map { String(format: "%02d", $0) }
        if !containers.isEmpty { rowNumbers.append("00") }
        rowNumbers.append(contentsOf: stride(from: 1, through: maxOdd, by: 2).map { String(format: "%02d", $0) })
        result.rowNumbers = rowNumbers

        let tiers = Set(containers.map { Int($0.tier) ?? 0 })
        result.deckTierNumbers = tiers.filter { $0 >= hatchTier }.sorted(by: >).map { String(format: "%02d", $0) }
        result.holdTierNumbers = tiers.filter { $0 < hatchTier }.sorted(by: >).map { String(format: "%02d", $0) }

        var specials = Set<Int>()
        for index in groupIndices {
            let bayA = String(format: "%02d", index * 4 - 3)
            let bay40 = String(format: "%02d", index * 4 - 2)
            let bayB = String(format: "%02d", index * 4 - 1)
            let hasA = containers.contains { $0.bay == bayA }
            let hasB = containers.contains { $0.bay == bayB }
            let hasForty = containers.contains { $0.bay == bay40 }
            if hasForty && !hasA && !hasB { specials.insert(index) }
        }
        result.specialGroupIndices = specials

        return result
    }
}

// MARK: - 持久化快照（M10）

/// 全部状态单一快照：一次编码、单键写入，保证导入/修改后的持久化原子性
private struct PersistedState: Codable {
    var containers: [ReeferContainer]
    var dangerousContainers: [DangerousContainer]
    var shipContainers: [ShipContainer]
    var shipDeparturePort: String
    var modificationLog: [ModificationRecord]
    var layout: ShipLayout
    /// 冷箱是否为示例数据；nil 表示旧版本快照（无此字段），需迁移推断
    var isSampleData: Bool?

    enum CodingKeys: String, CodingKey {
        case containers, dangerousContainers, shipContainers, shipDeparturePort, modificationLog, layout, isSampleData
    }

    init(containers: [ReeferContainer], dangerousContainers: [DangerousContainer],
         shipContainers: [ShipContainer], shipDeparturePort: String,
         modificationLog: [ModificationRecord], layout: ShipLayout, isSampleData: Bool) {
        self.containers = containers
        self.dangerousContainers = dangerousContainers
        self.shipContainers = shipContainers
        self.shipDeparturePort = shipDeparturePort
        self.modificationLog = modificationLog
        self.layout = layout
        self.isSampleData = isSampleData
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        containers = try c.decodeIfPresent([ReeferContainer].self, forKey: .containers) ?? []
        dangerousContainers = try c.decodeIfPresent([DangerousContainer].self, forKey: .dangerousContainers) ?? []
        shipContainers = try c.decodeIfPresent([ShipContainer].self, forKey: .shipContainers) ?? []
        shipDeparturePort = try c.decodeIfPresent(String.self, forKey: .shipDeparturePort) ?? ""
        modificationLog = try c.decodeIfPresent([ModificationRecord].self, forKey: .modificationLog) ?? []
        layout = try c.decodeIfPresent(ShipLayout.self, forKey: .layout) ?? ShipLayout()
        isSampleData = try c.decodeIfPresent(Bool.self, forKey: .isSampleData)
    }
}

// MARK: - 冷箱修改结果（S7）

/// updateContainer 的结果：
/// - success：已保存
/// - successWithWarning：已保存，但存在需要提示的问题（如舱位与他人冲突）
/// - failed：未保存（如箱号不存在）
enum ContainerUpdateResult: Equatable {
    case success
    case successWithWarning(String)
    case failed(String)
}

// MARK: - 导入结果统计（S7）

/// 导入结果统计：实际导入数量与因重复被跳过的数量
struct ImportSummary: Equatable {
    var imported: Int = 0
    var duplicateNumbers: Int = 0
    var duplicatePositions: Int = 0
}

extension ImportSummary {
    /// S7：汇总导入结果文案（含被跳过的重复箱号/舱位数量）
    func message(unit: String) -> String {
        var skipped: [String] = []
        if duplicateNumbers > 0 { skipped.append("重复箱号 \(duplicateNumbers) 个") }
        if duplicatePositions > 0 { skipped.append("重复舱位 \(duplicatePositions) 个") }
        let skipText = skipped.isEmpty ? "" : "，已跳过 \(skipped.joined(separator: "、"))"
        return "成功导入 \(imported) 个\(unit)\(skipText)"
    }
}

// MARK: - 内置示例数据（仅在显式“载入示例数据”时使用）

extension ReeferStore {
    static let sampleData: [ReeferContainer] = [
        ReeferContainer(containerNumber: "MSCU7304601", bay: "02", row: "00", tier: "04",
                        temperature: -18.0, ventilation: "开"),
        ReeferContainer(containerNumber: "MAEU4482110", bay: "01", row: "02", tier: "06"),
        ReeferContainer(containerNumber: "TEMU9901234", bay: "03", row: "01", tier: "08",
                        temperature: 4.0, ventilation: "开"),
        ReeferContainer(containerNumber: "OOLU5123476", bay: "01", row: "01", tier: "82",
                        temperature: -1.5, ventilation: "关"),
        ReeferContainer(containerNumber: "CGMU3322110", bay: "03", row: "02", tier: "84",
                        temperature: -20.0, ventilation: "开"),
        ReeferContainer(containerNumber: "MSCU7304602", bay: "06", row: "00", tier: "82",
                        temperature: -25.0, ventilation: "开"),
        ReeferContainer(containerNumber: "HLCU8877665", bay: "05", row: "03", tier: "04",
                        temperature: 5.0),
        ReeferContainer(containerNumber: "MSCU7304990", bay: "07", row: "04", tier: "06"),
        ReeferContainer(containerNumber: "OOLU5123999", bay: "05", row: "02", tier: "86",
                        ventilation: "开"),
        ReeferContainer(containerNumber: "HLCU8877990", bay: "07", row: "01", tier: "10",
                        temperature: 2.0, ventilation: "关"),
        ReeferContainer(containerNumber: "MAEU4482333", bay: "10", row: "00", tier: "04",
                        temperature: 0.5, ventilation: "开"),
        ReeferContainer(containerNumber: "MAEU4482341", bay: "09", row: "06", tier: "06",
                        temperature: -0.5),
        ReeferContainer(containerNumber: "CGMU3322777", bay: "11", row: "01", tier: "82",
                        temperature: -18.0, ventilation: "开"),
        ReeferContainer(containerNumber: "TEMU9901666", bay: "09", row: "07", tier: "08"),
        ReeferContainer(containerNumber: "OOLU5123555", bay: "11", row: "03", tier: "06",
                        temperature: 4.0, ventilation: "关"),
    ]
}

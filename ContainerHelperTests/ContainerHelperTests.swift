//
//  ContainerHelperTests.swift
//  ContainerHelperTests
//
//  Created by 任肇卿 on 2026/11/7.
//

import Testing
import Foundation
@testable import ContainerHelper

struct ContainerHelperTests {

    // R10：补充针对位置解析与尺寸分类的有效断言

    @Test func stowagePositionParsing() {
        let pos = StowagePosition(parsing: "51208")
        #expect(pos?.bay == "05")
        #expect(pos?.row == "12")
        #expect(pos?.tier == "08")
        #expect(pos?.string == "051208")
    }

    @Test func stowagePositionRejectsInvalidInput() {
        #expect(StowagePosition(parsing: "") == nil)
        #expect(StowagePosition(parsing: "1234") == nil)
        #expect(StowagePosition(parsing: "1234567") == nil)
        #expect(StowagePosition(parsing: "12a456") == nil)
    }

    @Test func containerSizeClassification() {
        let layout = ShipLayout()
        #expect(layout.containerSize(bay: "02") == .fortyFoot)
        #expect(layout.containerSize(bay: "01") == .twentyFoot)
        #expect(layout.containerSize(bay: "03") == .twentyFoot)
        #expect(layout.containerSize(bay: "04") == .invalid)
        #expect(layout.containerSize(bay: "00") == .invalid)
        #expect(layout.containerSize(bay: "x") == .invalid)
    }

    @Test func adaptiveThumbnailColumnWidth() {
        // 21 列、可用 163pt：9pt 固定列宽会溢出，必须压缩到 163 / 21 ≈ 7.76pt
        let width = ShipStowageGrid.thumbnailColumnWidth(availableWidth: 163, columnCount: 21)
        #expect(abs(Double(width) - 163.0 / 21.0) < 0.0001)
        #expect(width * 21 <= 163)

        // 列数较少时不超过原来的 9pt 上限
        #expect(ShipStowageGrid.thumbnailColumnWidth(availableWidth: 163, columnCount: 13) == 9)

        // 尚未量到宽度或列数为 0 时回退固定列宽
        #expect(ShipStowageGrid.thumbnailColumnWidth(availableWidth: 0, columnCount: 21) == 9)
        #expect(ShipStowageGrid.thumbnailColumnWidth(availableWidth: 163, columnCount: 0) == 9)
    }

    @Test func specialCargoEmptyAndSampleState() {
        let (store, cleanup) = makeIsolatedStore()
        defer { cleanup() }
        // 全新安装：无持久化数据时应处于空态
        #expect(store.isSpecialCargoEmpty)
        #expect(!store.isShowingSampleData)

        // 显式载入示例数据后，应被识别为示例数据且不再为空
        store.loadSampleData()
        #expect(store.isShowingSampleData)
        #expect(!store.isSpecialCargoEmpty)

        // 再次清空回到空态
        store.clearSpecialCargoData()
        #expect(store.isSpecialCargoEmpty)
        #expect(!store.isShowingSampleData)
    }

    @Test func importReplacesSampleData() {
        let (store, cleanup) = makeIsolatedStore()
        defer { cleanup() }
        store.loadSampleData()
        #expect(store.isShowingSampleData)

        let summary = store.importContainers([
            ReeferContainer(containerNumber: "TEST1234567", bay: "01", row: "00", tier: "02", temperature: -18.0)
        ])
        #expect(summary.imported == 1)
        #expect(!store.isShowingSampleData)
    }

    @Test func editSampleClearsFlag() {
        let (store, cleanup) = makeIsolatedStore()
        defer { cleanup() }
        store.loadSampleData()
        #expect(store.isShowingSampleData)

        // 修改任意示例冷箱后，应退出演示态
        let result = store.updateContainer(number: "MSCU7304601", bay: "02", row: "00", tier: "04", temperature: -20.0)
        #expect(result == .success)
        #expect(!store.isShowingSampleData)
    }

    @Test func importDangerousClearsSampleReefers() {
        let (store, cleanup) = makeIsolatedStore()
        defer { cleanup() }
        store.loadSampleData()
        #expect(store.isShowingSampleData)

        let summary = store.importDangerousContainers([
            DangerousContainer(containerNumber: "ABCU1234567", bay: "01", row: "00", tier: "02",
                               unNoImoClass: "3", loadUnloadPort: "SIN/USLAX")
        ])
        #expect(summary.imported == 1)
        // 导入真实危险品后退出演示态，并清除示例冷箱，避免混存
        #expect(!store.isShowingSampleData)
        #expect(store.totalContainerCount == 0)
    }

    @Test func migrationInfersSampleData() {
        let (defaults, cleanup) = makeIsolatedDefaults()
        defer { cleanup() }
        // 模拟旧版本快照：无 isSampleData 字段，含未改动的 15 条示例冷箱
        writeLegacySnapshot(to: defaults)
        let store = ReeferStore(defaults: defaults)
        #expect(store.isShowingSampleData)
    }
}

// MARK: - 测试隔离与迁移辅助

private func makeIsolatedDefaults() -> (defaults: UserDefaults, cleanup: () -> Void) {
    let suiteName = "ContainerHelperTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suiteName)!
    let cleanup = { defaults.removePersistentDomain(forName: suiteName) }
    return (defaults, cleanup)
}

private func makeIsolatedStore() -> (store: ReeferStore, cleanup: () -> Void) {
    let (defaults, cleanup) = makeIsolatedDefaults()
    return (ReeferStore(defaults: defaults), cleanup)
}

private func writeLegacySnapshot(to defaults: UserDefaults) {
    let snapshot = LegacySnapshot(containers: ReeferStore.sampleData,
                                  dangerousContainers: [],
                                  shipContainers: [],
                                  shipDeparturePort: "",
                                  modificationLog: [],
                                  layout: ShipLayout())
    defaults.set(try! JSONEncoder().encode(snapshot), forKey: "specialCargoState.v1")
}

/// 旧版本持久化快照（不含 isSampleData 字段），用于迁移推断测试
private struct LegacySnapshot: Codable {
    var containers: [ReeferContainer]
    var dangerousContainers: [DangerousContainer]
    var shipContainers: [ShipContainer]
    var shipDeparturePort: String
    var modificationLog: [ModificationRecord]
    var layout: ShipLayout
}

//
//  ContainerHelperTests.swift
//  ContainerHelperTests
//
//  Created by 任肇卿 on 2026/11/7.
//

import Testing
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
}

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
}

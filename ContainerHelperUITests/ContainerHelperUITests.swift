//
//  ContainerHelperUITests.swift
//  ContainerHelperUITests
//
//  Created by 任肇卿 on 2026/11/7.
//

import XCTest

final class ContainerHelperUITests: XCTestCase {

    // R11：删除空模板方法；启动断言由 LaunchTests 的 testLaunch 覆盖

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchPerformance() throws {
        if #available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 7.0, *) {
            measure(metrics: [XCTApplicationLaunchMetric()]) {
                XCUIApplication().launch()
            }
        }
    }
}

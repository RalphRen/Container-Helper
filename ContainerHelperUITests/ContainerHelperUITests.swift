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

final class AppStoreCaptureUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func capture(_ name: String) throws {
        Thread.sleep(forTimeInterval: 0.8)
        let folder = UIDevice.current.userInterfaceIdiom == .pad
            ? "/tmp/containerhelper-appstore-work/raw/ipad13"
            : "/tmp/containerhelper-appstore-work/raw/iphone16pro"
        let url = URL(fileURLWithPath: folder).appendingPathComponent(name + ".png")
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: url)
        print("CAPTURE \(name) \(png.count) bytes")
    }

    private func scrollToHittable(_ element: XCUIElement, app: XCUIApplication, maxSwipes: Int = 10) {
        var n = 0
        while !element.isHittable && n < maxSwipes {
            app.swipeUp()
            n += 1
        }
        if n > 0 { Thread.sleep(forTimeInterval: 1.2) }
    }

    @MainActor
    func testCapture() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.navigationBars["特殊箱列表"].waitForExistence(timeout: 20))
        try capture("01-special-list")

        let bay02 = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Bay02,")).firstMatch
        XCTAssertTrue(bay02.waitForExistence(timeout: 5))
        bay02.tap()
        XCTAssertTrue(app.navigationBars["Bay02"].waitForExistence(timeout: 8))
        try capture("02-bay-plan")

        let coldCell = app.buttons["00001"].firstMatch
        XCTAssertTrue(coldCell.waitForExistence(timeout: 5))
        coldCell.tap()
        XCTAssertTrue(app.navigationBars["DEMO1000001"].waitForExistence(timeout: 8))
        try capture("03-reefer-detail")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Bay02"].waitForExistence(timeout: 5))
        let dangerCell = app.buttons["00016"].firstMatch
        XCTAssertTrue(dangerCell.waitForExistence(timeout: 5))
        dangerCell.tap()
        XCTAssertTrue(app.navigationBars["DEMO1000016"].waitForExistence(timeout: 8))
        try capture("04-dangerous-detail")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Bay02"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["特殊箱列表"].waitForExistence(timeout: 5))

        let mode = app.buttons.matching(identifier: "rectangle.split.2x1").firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 5))
        mode.tap()
        XCTAssertTrue(app.navigationBars["全船集装箱"].waitForExistence(timeout: 8))
        try capture("05-fullship-overview")

        let filter = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "line.3.horizontal.decrease.circle")).firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        filter.tap()
        XCTAssertTrue(app.staticTexts["筛选"].waitForExistence(timeout: 5))
        try capture("06-fullship-filter")

        let mode2 = app.buttons.matching(identifier: "rectangle.split.2x1").firstMatch
        XCTAssertTrue(mode2.waitForExistence(timeout: 5))
        mode2.tap()
        XCTAssertTrue(app.navigationBars["特殊箱列表"].waitForExistence(timeout: 8))
        let history = app.buttons.matching(identifier: "clock.arrow.circlepath").firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 5))
        history.tap()
        XCTAssertTrue(app.navigationBars["修改记录"].waitForExistence(timeout: 8))
        try capture("07-modification-log")
    }

    @MainActor
    func testDetailProbe() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.navigationBars["特殊箱列表"].waitForExistence(timeout: 20))
        let bay02 = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Bay02,")).firstMatch
        XCTAssertTrue(bay02.waitForExistence(timeout: 5))
        bay02.tap()
        XCTAssertTrue(app.navigationBars["Bay02"].waitForExistence(timeout: 8))
        let cell = app.buttons["00001"].firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 5))
        print("CELL hittable", cell.isHittable)
        cell.tap()
        Thread.sleep(forTimeInterval: 2)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: URL(fileURLWithPath: "/tmp/containerhelper-appstore-work/logs/grid-tap-probe.png"))
        try app.debugDescription.write(toFile: "/tmp/containerhelper-appstore-work/logs/ui-grid-tap-probe.txt", atomically: true, encoding: .utf8)
        print("NAVBARS", app.navigationBars.allElementsBoundByIndex.map { $0.identifier })
    }

    @MainActor
    func testOrientationProbe() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.navigationBars["特殊箱列表"].waitForExistence(timeout: 20))
        Thread.sleep(forTimeInterval: 1.5)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: URL(fileURLWithPath: "/tmp/containerhelper-appstore-work/logs/ipad-landscape-probe.png"))
        print("LANDSCAPE PROBE WRITTEN")
    }
}

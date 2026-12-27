import XCTest

final class FitRoomUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// 3D 已归档，Tab 只剩 2D 试穿 / 衣橱 / 搭配 / 成片
    @MainActor
    func testTabsExposeOnlyTwoDTryOn() throws {
        resetTestData()
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["2D 试穿"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.tabBars.buttons["3D 试穿"].exists)
        XCTAssertTrue(app.images["tryOn2DImage"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testSwitchViewAngleByButtons() throws {
        resetTestData()
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()

        let center = app.buttons["angleCenter"]
        XCTAssertTrue(center.waitForExistence(timeout: 10))
        XCTAssertTrue(center.label.contains("正视图"))

        app.buttons["angleNext"].tap()
        XCTAssertTrue(
            app.buttons["angleCenter"].waitForExistence(timeout: 3)
        )
        XCTAssertTrue(app.buttons["angleCenter"].label.contains("右前45"))

        app.buttons["angleNext"].tap()
        XCTAssertTrue(app.buttons["angleCenter"].label.contains("正右"))

        // 点中间按钮回正
        app.buttons["angleCenter"].tap()
        XCTAssertTrue(app.buttons["angleCenter"].label.contains("正视图"))

        // 逆向一格应回到左前45
        app.buttons["anglePrev"].tap()
        XCTAssertTrue(app.buttons["angleCenter"].label.contains("左前45"))
    }

    /// 设置页：齿轮能打开、能改开关、能跳去成片分段
    @MainActor
    func testSettingsSheetOpensAndJumpsToShots() throws {
        resetTestData()
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()

        let gear = app.buttons["openSettings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()

        XCTAssertTrue(app.staticTexts["浏览与出图"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["我的东西"].exists)
        XCTAssertTrue(app.switches["settingsOnlyCompatible"].exists)

        // 点「我的成片」→ 设置收起、落到搭配 Tab 的成片分段
        app.buttons["settingsShotsCount"].tap()
        XCTAssertTrue(app.buttons["成片"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["成片"].isSelected)
    }

    @MainActor
    private func resetTestData() {
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests", "-fitroom.reset"]
        app.launch()
        app.terminate()
    }
}

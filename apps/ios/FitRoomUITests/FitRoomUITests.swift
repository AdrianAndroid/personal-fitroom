import XCTest

final class FitRoomUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// 3D 已归档，Tab 只剩 2D 试穿 / 衣橱 / 搭配（成品层已撤）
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

    /// 设置页：齿轮能打开、能改开关、能跳去「我的搭配」
    @MainActor
    func testSettingsSheetOpensAndJumpsToOutfits() throws {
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

        XCTAssertFalse(app.buttons["settingsShotsCount"].exists, "成片行应当已经撤掉")

        // 点「我的搭配」→ 设置收起、落到搭配 Tab
        app.buttons["settingsOutfitsCount"].tap()
        XCTAssertTrue(app.navigationBars["搭配"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["成片"].exists, "搭配页不该再有分段")
    }

    /// 衣橱左上角 ＋ 弹 popover，两项直达录入页（8 个方位槽）
    @MainActor
    func testWardrobeOpensImportWizard() throws {
        resetTestData()
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["衣橱"].waitForExistence(timeout: 10))
        app.tabBars.buttons["衣橱"].tap()

        let add = app.buttons["wardrobeAdd"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()

        // popover 里只有两项
        XCTAssertTrue(app.buttons["wardrobeAddAvatar"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["wardrobeAddGarment"].exists)

        app.buttons["wardrobeAddGarment"].tap()

        // 直接进录入页：8 个方位槽、正面必填、底部完成
        XCTAssertTrue(app.navigationBars["录入衣服"].waitForExistence(timeout: 5))
        let frontSlot = app.buttons["importSlot_front"]
        XCTAssertTrue(frontSlot.exists)
        XCTAssertTrue(frontSlot.label.contains("示例已就位"), "空槽要有方位示例，不能只有一个加号")
        // 衣服只要正面 + 背面两张平铺图，不该出现 45°/侧面槽
        XCTAssertTrue(app.buttons["importSlot_back"].exists)
        XCTAssertFalse(app.buttons["importSlot_bl45"].exists, "衣服录入不该要求 8 个方位")
        XCTAssertTrue(app.segmentedControls["importGarmentSlot"].exists, "衣服录入要能选类别")
        XCTAssertTrue(app.textFields["importName"].exists)
        XCTAssertFalse(app.buttons["importDone"].isEnabled, "正面没图时完成应置灰")
    }

    /// 人像要 8 个方位：竖格、全身示例
    @MainActor
    func testAvatarImportHasEightAngles() throws {
        resetTestData()
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["衣橱"].waitForExistence(timeout: 10))
        app.tabBars.buttons["衣橱"].tap()
        app.buttons["wardrobeAdd"].tap()
        app.buttons["wardrobeAddAvatar"].tap()

        XCTAssertTrue(app.navigationBars["录入人像"].waitForExistence(timeout: 5))
        for angle in ["front", "fr45", "right", "br45", "back", "bl45", "left", "fl45"] {
            XCTAssertTrue(app.buttons["importSlot_\(angle)"].exists, "人像缺 \(angle) 槽")
        }
        XCTAssertFalse(app.buttons["importGarmentSlot"].exists, "人像不该有类别分段")
    }

    @MainActor
    private func resetTestData() {
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests", "-fitroom.reset"]
        app.launch()
        app.terminate()
    }
}

import XCTest

final class FitRoomUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        addUIInterruptionMonitor(withDescription: "系统权限弹窗") { alert in
            Self.tapAllowedButton(in: alert)
        }
    }

    /// 真机首次启动可能弹 SpringBoard 权限框，拦住后续 tap；先记录文案再放行
    private func dismissSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        guard alert.exists else { return }
        let texts = alert.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
        let buttons = alert.buttons.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
        NSLog("[UITest] 系统弹窗: %@ ; 按钮: %@", texts, buttons)
        if Self.tapAllowedButton(in: alert) {
            Thread.sleep(forTimeInterval: 0.3)
        }
    }

    private static func tapAllowedButton(in alert: XCUIElement) -> Bool {
        for label in ["无线局域网与蜂窝网络", "仅限无线局域网", "允许", "好", "Allow", "OK", "继续"] {
            let button = alert.buttons[label]
            if button.exists {
                button.tap()
                return true
            }
        }
        return false
    }

    /// 成品 Tab 为首屏，另有 2D 试穿 / 衣橱；空库时成品页给「去试穿」，试穿页给生成入口
    @MainActor
    func testTabsExposeResultsTryOnAndWardrobe() throws {
        resetTestData()
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()
        dismissSystemAlerts()

        XCTAssertTrue(app.tabBars.buttons["成品"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["2D 试穿"].exists)
        XCTAssertTrue(app.tabBars.buttons["衣橱"].exists)
        XCTAssertFalse(app.tabBars.buttons["3D 试穿"].exists)
        XCTAssertFalse(app.tabBars.buttons["搭配"].exists)

        // 没有成品时先停在成品空态，点「去试穿」才进试穿页
        XCTAssertTrue(app.descendants(matching: .any)["resultEmpty"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.images["resultImage"].exists, "空库不该预置成品图")
        app.buttons["resultGoTryOn"].tap()
        XCTAssertTrue(app.buttons["angleCenter"].waitForExistence(timeout: 10),
                      "点「去试穿」应进入 2D 试穿页")
        // 真机验收会注入用户人像与单品：空库给「先在衣橱选好单品」，有录入素材时画布显示人像
        if app.descendants(matching: .any)["tryOn2DMissing"].exists {
            XCTAssertFalse(app.images["tryOn2DImage"].exists, "空库不该预置成品图")
        }
    }

    @MainActor
    func testSwitchViewAngleByButtons() throws {
        resetTestData()
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()
        dismissSystemAlerts()

        XCTAssertTrue(app.tabBars.buttons["2D 试穿"].waitForExistence(timeout: 10))
        app.tabBars.buttons["2D 试穿"].tap()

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

    /// 设置页：齿轮能打开、能填服务地址并跨重启留存、过时的行都不在了
    @MainActor
    func testSettingsSheetOpensAndSavesServiceURL() throws {
        resetTestData()
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()
        dismissSystemAlerts()

        XCTAssertTrue(app.tabBars.buttons["成品"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["resultOpenSettings"].exists, "成品首屏也要能打开设置")
        XCTAssertTrue(app.tabBars.buttons["2D 试穿"].exists)
        app.tabBars.buttons["2D 试穿"].tap()

        let gear = app.buttons["openSettings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()

        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["服务地址"].exists)
        XCTAssertFalse(app.switches["settingsOnlyCompatible"].exists, "「只看能出图」开关已撤")
        XCTAssertFalse(app.buttons["settingsShotsCount"].exists, "成片行应当已经撤掉")
        XCTAssertFalse(app.buttons["settingsOutfitsCount"].exists, "搭配入口已撤")

        let field = app.textFields["settingsBaseURL"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        dismissSystemAlerts()
        // 真机键盘唤起比模拟器慢，等键盘出现再输入，避免 "Neither element nor any descendant has keyboard focus"
        for _ in 0..<3 {
            field.tap()
            dismissSystemAlerts()
            Thread.sleep(forTimeInterval: 0.5)
            if app.keyboards.firstMatch.exists { break }
        }
        field.typeText("http://192.168.1.8:8787")
        app.buttons["完成"].tap()

        // 重开设置，地址还在（写进了本地快照）
        XCTAssertTrue(gear.waitForExistence(timeout: 5))
        gear.tap()
        XCTAssertTrue(app.textFields["settingsBaseURL"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["settingsBaseURL"].value as? String, "http://192.168.1.8:8787")
    }

    /// 衣橱左上角 ＋ 弹 popover，两项直达录入页（8 个方位槽）
    @MainActor
    func testWardrobeOpensImportWizard() throws {
        resetTestData()
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()
        dismissSystemAlerts()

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
        XCTAssertTrue(frontSlot.label.contains("正面图"), "空槽应标注真实方位，不再画模拟示例图")
        XCTAssertFalse(frontSlot.label.contains("示例"), "空槽不该出现模拟示例")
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
        dismissSystemAlerts()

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

    /// 侧边栏与单品卡只显示真实录入的缩略图，不画 SF Symbol 假图标
    @MainActor
    func testRailAndPickerUseRealThumbnails() throws {
        resetTestData()
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()
        dismissSystemAlerts()

        XCTAssertTrue(app.tabBars.buttons["2D 试穿"].waitForExistence(timeout: 10))
        app.tabBars.buttons["2D 试穿"].tap()

        let rail = app.buttons["rail-top"]
        XCTAssertTrue(rail.waitForExistence(timeout: 5))
        XCTAssertTrue(rail.images["realThumbnail"].exists, "侧边栏应显示真实录入的缩略图")

        rail.tap()
        XCTAssertTrue(app.buttons["pickerClose"].waitForExistence(timeout: 5))
        let tile = app.buttons["tryOn2DItem-17-gray-tshirt-360"]
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        XCTAssertTrue(tile.images["realThumbnail"].exists, "单品卡应显示真实录入的缩略图")
    }

    @MainActor
    private func resetTestData() {
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests", "-fitroom.reset"]
        app.launch()
        dismissSystemAlerts()
        app.terminate()
    }
}

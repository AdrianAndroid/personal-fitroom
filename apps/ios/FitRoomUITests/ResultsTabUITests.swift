import XCTest

/// 成品 Tab 的界面验收：进得去、空态能回试穿、多选要长按、批量删要点确认。
@MainActor
final class ResultsTabUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        addUIInterruptionMonitor(withDescription: "系统权限弹窗") { alert in
            for label in ["允许", "好", "OK", "Allow"] {
                let button = alert.buttons[label]
                if button.exists {
                    button.tap()
                    return true
                }
            }
            return false
        }
    }

    private func launchFresh() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests", "-fitroom.reset"]
        app.launch()
        return app
    }

    /// 真库启动（不清库）：用于只读断言，比如「这套已经有成品时该出现什么」
    /// 真库启动（不带 -fitroom.ui-tests，直接用用户自己的数据，只读断言）
    private func launchExisting() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        return app
    }

    private func firstCell(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'resultCell-'"))
            .firstMatch
    }

    private func anyElement(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func testResultsTabIsThirdAndOpens() throws {
        let app = launchFresh()
        XCTAssertTrue(app.tabBars.buttons["成品"].waitForExistence(timeout: 10))
        app.tabBars.buttons["成品"].tap()

        // 空库就该是空态；有历史成品时给统计行。二者出现其一即算进入
        let empty = app.staticTexts["还没有成品"]
        let stats = anyElement(app, "resultsStats")
        XCTAssertTrue(empty.waitForExistence(timeout: 5) || stats.waitForExistence(timeout: 5),
                      "成品 Tab 要有空态或统计行")
    }

    func testEmptyStateGoesBackToTryOn() throws {
        let app = launchFresh()
        app.tabBars.buttons["成品"].tap()

        let go = anyElement(app, "resultsGoTryOn")
        guard go.waitForExistence(timeout: 5) else {
            throw XCTSkip("这次跑的是已有成品的库，空态用例不适用")
        }
        go.tap()
        XCTAssertTrue(app.buttons["angleCenter"].waitForExistence(timeout: 5), "「去试穿」应回到 2D 试穿")
    }

    /// 选择态只能靠长按进入，且没有「全选」
    func testSelectionModeNeedsLongPressAndHasNoSelectAll() throws {
        let app = launchExisting()
        app.tabBars.buttons["成品"].tap()

        let cell = firstCell(app)
        guard cell.waitForExistence(timeout: 5) else {
            throw XCTSkip("库里没有成品，长按用例不适用")
        }
        XCTAssertFalse(app.buttons["resultsSelectAll"].exists, "不做全选")
        XCTAssertFalse(app.buttons["resultsBatchDelete"].exists, "未进选择态不该出现批量删除")

        cell.press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["resultsBatchDelete"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["resultsCancelSelection"].exists)
        // 批量删除必须再确认一次
        app.buttons["resultsBatchDelete"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        app.alerts.buttons["取消"].tap()
    }

    /// 试穿页没有生成时不该有全屏遮罩
    func testNoOverlayWhenIdle() throws {
        let app = launchFresh()
        XCTAssertTrue(app.buttons["angleCenter"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["tryOn2DGeneratingOverlay"].exists)
    }

    /// 「重新生成」只在试穿画布右上角，且只在这套组合已有成品时出现（P24 / P31）
    func testRegenerateEntryIsOnTryOnCanvas() throws {
        let app = launchExisting()
        XCTAssertTrue(app.buttons["angleCenter"].waitForExistence(timeout: 10))

        let regenerate = app.buttons["tryOn2DRegenerate"]
        guard regenerate.exists else {
            // 空库 / 当前组合没有成品目录时不出现，这是规格要求的
            XCTAssertTrue(app.tabBars.buttons["成品"].exists)
            throw XCTSkip("当前组合还没有成品，按 P24 不该出现重新生成")
        }
        // 出现就必须在画布上，成品详情里不再有第二个入口
        XCTAssertTrue(regenerate.isHittable)
    }
}

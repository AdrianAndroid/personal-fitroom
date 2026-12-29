import XCTest

/// 任务 8.4：服务端出毛病时，客户端必须「显性失败」——不落记录、不显示假图、给可点的重试。
///
/// 用例通过 mock 服务的故障注入开关（`POST /api/rules` 的 `fault`）制造真实故障，
/// 再走用户路径选一套新组合触发自动出图，断言画布进入失败态而不是停在旧图或空白。
/// 图内容对不对列不进自动化（P10），这里只判「有没有明确失败」。
@MainActor
final class ServiceFaultUITests: XCTestCase {
    private var serviceURL: String {
        ProcessInfo.processInfo.environment["FITROOM_SERVICE_URL"] ?? "http://192.168.18.192:8787"
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        // 真机上测试进程打局域网会被系统网络策略挡住，所以故障由跑测试前用 curl 注入：
        //   curl -X POST .../api/rules -d '{"fault":{"mode":"http_5xx","remaining":3}}'
        // 只有确认已经注入时才跑这条用例
        try XCTSkipIf(ProcessInfo.processInfo.environment["FITROOM_EXPECT_FAULT"] == nil,
                      "没注入故障（设 FITROOM_EXPECT_FAULT=1 并先用 curl 打开 http_5xx）")
    }

    func testHttp5xxShowsExplicitFailureWithoutSaving() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["2D 试穿"].waitForExistence(timeout: 10), "启动应落在 2D 试穿")

        cancelGeneratingIfNeeded(app)
        // 基线套数要在成品页读（试穿页没有「共 N 套」标签），读完切回试穿继续
        let baseline = try baselineResultCount(app)
        try configureServiceURL(in: app)

        // 直接点顶栏「生成这套试穿图」打服务：不换单品，避免换品时的隐式取消把失败态清掉。
        // 启动时同一套已经被自动试过一次（不再自动重发），手动点才会真的再打一次。
        let generateButton = app.buttons["tryOn2DGenerateTop"]
        XCTAssertTrue(generateButton.waitForExistence(timeout: 10), "顶栏应有生成按钮")
        try XCTSkipIf(!generateButton.isEnabled, "当前没有可生成的组合（缺人像或单品），跳过")
        generateButton.tap()

        // 出图打到 503：画布必须给失败态（带重试），而不是停在上一个人像/成品
        let failed = app.descendants(matching: .any)["tryOn2DFailedOverlay"]
        XCTAssertTrue(failed.waitForExistence(timeout: 45), "服务 5xx 时画布应显示失败态")
        XCTAssertTrue(app.buttons["重试"].exists, "失败态必须有可点的重试")
        // 容器 identifier 会覆盖子元素标识，这里按按钮文案找
        XCTAssertTrue(app.buttons["复制诊断"].exists, "失败态要能复制诊断信息")

        // 失败不落成品：成品 Tab 的套数不应因这次失败增加
        app.tabBars.buttons["成品"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '共 '"))
            .firstMatch.waitForExistence(timeout: 10), "成品页应有套数标签")
        XCTAssertEqual(resultCount(app), baseline, "失败不该新增成品记录")
    }

    // MARK: - 步骤

    private func cancelGeneratingIfNeeded(_ app: XCUIApplication) {
        let overlay = app.descendants(matching: .any)["tryOn2DGeneratingOverlay"]
        guard overlay.waitForExistence(timeout: 3) else { return }
        if app.buttons["取消"].waitForExistence(timeout: 3) {
            app.buttons["取消"].tap()
        }
        Thread.sleep(forTimeInterval: 0.6)
    }

    private func configureServiceURL(in app: XCUIApplication) throws {
        let settingsButton = app.buttons["openSettings"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8), "缺少设置入口")
        let field = app.textFields["settingsBaseURL"]
        for _ in 0..<3 {
            settingsButton.tap()
            if field.waitForExistence(timeout: 5) { break }
            Thread.sleep(forTimeInterval: 0.8)
        }
        XCTAssertTrue(field.waitForExistence(timeout: 5), "设置里应有服务地址输入框")
        field.tap()
        field.press(forDuration: 1.2)
        if app.menuItems["全选"].waitForExistence(timeout: 2) {
            app.menuItems["全选"].tap()
        } else if app.menuItems["Select All"].waitForExistence(timeout: 2) {
            app.menuItems["Select All"].tap()
        }
        field.typeText(serviceURL)
        if (field.value as? String) != serviceURL {
            let current = (field.value as? String) ?? ""
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 6))
            field.typeText(serviceURL)
        }
        XCTAssertEqual(field.value as? String, serviceURL, "服务地址要原样写进去")
        app.buttons["完成"].tap()
        XCTAssertTrue(app.buttons["angleCenter"].waitForExistence(timeout: 10))
    }

    /// 切到成品页读一次套数，再切回试穿页
    private func baselineResultCount(_ app: XCUIApplication) throws -> Int {
        app.tabBars.buttons["成品"].tap()
        let stats = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '共 '")).firstMatch
        guard stats.waitForExistence(timeout: 10) else { throw XCTSkip("成品页没出现套数标签，无法对账") }
        let value = resultCount(app)
        app.tabBars.buttons["2D 试穿"].tap()
        XCTAssertTrue(app.buttons["tryOn2DGenerateTop"].waitForExistence(timeout: 10), "应能切回试穿页")
        return value
    }

    private func resultCount(_ app: XCUIApplication) -> Int {
        let stats = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '共 '")).firstMatch
        guard stats.exists, let text = stats.label as String? else { return 0 }
        let digits = text.dropFirst(2).prefix { $0.isNumber }
        return Int(digits) ?? 0
    }

}

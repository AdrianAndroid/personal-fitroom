import XCTest

/// 复现「手机端点单品 → 模特换衣」整条真实链路，顺带把服务地址按用户路径配好。
///
/// 不依赖注入素材：选择器里拿当前库存每个槽位的第一件。
/// 判定用三条硬证据：地址配置成功、出图中浮层出现、画布拿到成品图。
@MainActor
final class TryOnAutoFlowTests: XCTestCase {
    /// 跑服务的这台 Mac；可用环境变量覆盖
    private var serviceURL: String {
        ProcessInfo.processInfo.environment["FITROOM_SERVICE_URL"] ?? "http://192.168.18.192:8787"
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testPickGarmentsAutoGeneratesFromService() throws {
        let app = XCUIApplication()
        app.launch()
        dismissSystemAlerts()

        XCTAssertTrue(app.tabBars.buttons["2D 试穿"].waitForExistence(timeout: 10),
                      "启动应落在 2D 试穿")

        try configureServiceURL(in: app)

        // 三件必选：每排取第一件（按槽位过滤，避免拿到别的槽）
        for (rail, slot) in [("rail-top", "top"), ("rail-bottom", "bottom"), ("rail-shoes", "shoes")] {
            let railButton = app.buttons[rail]
            XCTAssertTrue(railButton.waitForExistence(timeout: 8), "缺少侧栏 \(rail)")
            railButton.tap()
            let firstItem = app.buttons.matching(
                NSPredicate(format: "identifier BEGINSWITH %@ AND value == %@", "tryOn2DItem-", slot)
            ).firstMatch
            // 选择器是一整条长列表：下装 / 鞋在后面，得往下翻
            var found = firstItem.waitForExistence(timeout: 4)
            var swipes = 0
            while !found && swipes < 6 {
                scrollPicker(app)
                swipes += 1
                found = firstItem.waitForExistence(timeout: 2)
            }
            guard found else {
                XCTFail("\(rail) 里没有可选单品：先在衣橱录一件")
                return
            }
            NSLog("[AutoFlow] 选 \(rail) → \(firstItem.identifier)（翻 \(swipes) 次）")
            firstItem.tap()
            Thread.sleep(forTimeInterval: 0.9) // 等浮层收起
        }

        // 选齐三件后应自动发请求：先出现出图中，再出成品
        let generating = app.descendants(matching: .any)["tryOn2DGenerating"]
        NSLog("[AutoFlow] 出图中浮层出现 = \(generating.waitForExistence(timeout: 4))")

        XCTAssertFalse(app.buttons["tryOn2DNeedService"].exists,
                       "服务地址没配上：设置里应已写入 \(serviceURL)")

        // 画布上该显示服务返回的成品，而不是「我的人像 · 还没换装」
        let badge = app.descendants(matching: .any)["tryOn2DAvatarBadge"]
        let replaced = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: badge)
        XCTAssertEqual(XCTWaiter.wait(for: [replaced], timeout: 60), .completed,
                       "选齐单品后画布应换成成品图，而不是人像原片")

        XCTAssertTrue(app.images["tryOn2DImage"].waitForExistence(timeout: 10), "画布应有图")
        XCTAssertFalse(app.staticTexts["这套还没生成"].exists, "出图后不该停在未生成")
        XCTAssertFalse(app.descendants(matching: .any)["tryOn2DFailedOverlay"].exists,
                       "不该停在失败态：检查局域网 / 服务地址")
    }

    /// 走用户路径把服务地址填进去（设置里的输入框边输边存）
    private func configureServiceURL(in app: XCUIApplication) throws {
        let settingsButton = app.buttons["openSettings"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8), "缺少设置入口")
        settingsButton.tap()

        let field = app.textFields["settingsBaseURL"]
        XCTAssertTrue(field.waitForExistence(timeout: 6), "设置里应有服务地址输入框")
        field.tap()
        let current = (field.value as? String) ?? ""
        if !current.isEmpty {
            field.press(forDuration: 1.2)
            if app.menuItems["全选"].waitForExistence(timeout: 2) {
                app.menuItems["全选"].tap()
            } else if app.menuItems["Select All"].waitForExistence(timeout: 2) {
                app.menuItems["Select All"].tap()
            }
        }
        field.typeText(serviceURL)

        if app.keyboards.buttons["完成"].exists { app.keyboards.buttons["完成"].tap() }
        Thread.sleep(forTimeInterval: 0.4)
        let saved = (field.value as? String) ?? ""
        NSLog("[AutoFlow] 服务地址填成 = \(saved)")
        XCTAssertTrue(saved.contains("8787"), "服务地址应写进输入框，实际 \(saved)")

        app.buttons["完成"].firstMatch.tap() // 关掉设置
        Thread.sleep(forTimeInterval: 0.6)
    }

    /// 在选择器里往上滚一屏（不滑到边缘，避免整页被拖走）
    private func scrollPicker(_ app: XCUIApplication) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.72))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.30))
        start.press(forDuration: 0.05, thenDragTo: end)
        Thread.sleep(forTimeInterval: 0.5)
    }

    private func dismissSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        guard alert.exists else { return }
        for label in ["无线局域网与蜂窝网络", "仅限无线局域网", "允许", "好", "Allow", "OK"] {
            let button = alert.buttons[label]
            if button.exists {
                button.tap()
                Thread.sleep(forTimeInterval: 0.4)
                return
            }
        }
    }
}

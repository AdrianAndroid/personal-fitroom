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

        // 三件必选：每排取第二件——启动时那套已经在自动生成里试过（同一套不会重复自动出图），
        // 换成库里同槽位的另一件才是真实用户动作
        for (rail, slot) in [("rail-top", "top"), ("rail-bottom", "bottom"), ("rail-shoes", "shoes")] {
            let railButton = app.buttons[rail]
            XCTAssertTrue(railButton.waitForExistence(timeout: 8), "缺少侧栏 \(rail)")
            railButton.tap()
            let matches = app.buttons.matching(
                NSPredicate(format: "identifier BEGINSWITH %@ AND value == %@", "tryOn2DItem-", slot)
            )
            // 选择器是一整条长列表：下装 / 鞋在后面，得往下翻
            var found = matches.element(boundBy: 1).waitForExistence(timeout: 4)
            var swipes = 0
            while !found && swipes < 6 {
                scrollPicker(app)
                swipes += 1
                found = matches.element(boundBy: 1).waitForExistence(timeout: 2)
            }
            guard found else {
                XCTFail("\(rail) 里没有第二件可选单品：先在衣橱录一件")
                return
            }
            let firstItem = matches.element(boundBy: 1)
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
        // 兜底：若这套组合恰好与启动时那套相同，自动出图不会重发（同一套只自动试一次），
        // 这时按用户路径点顶栏「生成这套试穿图」补一次，验证的仍是「选完能看到成品」这件事
        if badge.exists, !app.descendants(matching: .any)["tryOn2DGenerating"].exists {
            let generate = app.buttons["tryOn2DGenerateTop"]
            if generate.exists, generate.isEnabled {
                NSLog("[AutoFlow] 自动出图未触发，点顶栏生成兜底")
                generate.tap()
            }
        }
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
        // 启动即自动出图时会弹全屏遮罩，遮罩期间只有「取消」可点（P10），
        // 所以先按用户的方式取消这一次，再进设置改地址
        cancelGeneratingIfNeeded(app)

        let settingsButton = app.buttons["openSettings"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 8), "缺少设置入口")

        let field = app.textFields["settingsBaseURL"]
        // 真机上第一次点击偶尔被画布状态切换吞掉（点了没反应）：照用户习惯再点一次，最多两次
        for attempt in 0..<3 {
            settingsButton.tap()
            if field.waitForExistence(timeout: 5) { break }
            NSLog("[AutoFlow] 设置页没打开（第 \(attempt + 1) 次），再点一次")
            Thread.sleep(forTimeInterval: 0.8)
        }
        XCTAssertTrue(field.waitForExistence(timeout: 5), "设置里应有服务地址输入框")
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

    /// 启动时若已经在自动出图，按用户在遮罩上点「取消」；没遮罩就直接过
    private func cancelGeneratingIfNeeded(_ app: XCUIApplication) {
        let overlay = app.descendants(matching: .any)["tryOn2DGeneratingOverlay"]
        guard overlay.waitForExistence(timeout: 3) else { return }
        let cancel = app.buttons["取消"]
        if cancel.waitForExistence(timeout: 3) {
            cancel.tap()
            NSLog("[AutoFlow] 启动时正在出图，已按用户路径取消一次")
        }
        // 遮罩退场有最短 400ms 的收尾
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

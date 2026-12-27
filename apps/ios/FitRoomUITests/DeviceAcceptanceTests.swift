import XCTest

/// OpenSpec `app-no-bundled-assets` 6.1 的真机端到端验收。
///
/// 依赖预先注入真机 App 沙盒的 1 人像 + 上衣/下装/鞋（见
/// `docs/dev-log/2026-12-27-device-acceptance.md`）；未注入时安静跳过，
/// 不影响模拟器或常规测试套件。走真实 App 沙盒、真实服务与真实持久化成品。
@MainActor
final class DeviceAcceptanceTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testDeviceGenerateEightViewsAndSurviveRestart() throws {
        let app = XCUIApplication()
        app.launch()
        dismissSystemAlerts()

        // 启动落在「成品」Tab，先切到 2D 试穿
        XCTAssertTrue(app.tabBars.buttons["成品"].waitForExistence(timeout: 8))
        app.tabBars.buttons["2D 试穿"].tap()

        // 没注入验收单品时跳过（常规测试环境：rail-top 空库也在，必须看选择器里有没有注入项）
        guard app.buttons["rail-top"].waitForExistence(timeout: 8),
              select("rail-top", item: "accept-top", app: app, required: false) else {
            NSLog("[DeviceAcceptance] 未检测到注入的验收素材，跳过")
            return
        }

        // 1) 从选择器逐件点选上衣 / 下装 / 鞋（真实用户操作）
        select("rail-bottom", item: "accept-bottom", app: app)
        select("rail-shoes", item: "accept-shoes", app: app)

        // 2) 重启确认选中项持久化，并让画布从模型回读
        app.terminate()
        app.launch()
        dismissSystemAlerts()
        app.tabBars.buttons["2D 试穿"].tap()

        // 3) 顶部生成按钮可用，点击触发真实网络请求
        let generateTop = app.buttons["tryOn2DGenerateTop"]
        XCTAssertTrue(generateTop.waitForExistence(timeout: 8))
        XCTAssertTrue(generateTop.isEnabled, "选齐人像 + 三件单品后应能生成")
        generateTop.tap()

        // 4) 首次联网时 iOS 会弹「允许 FitRoom 使用无线数据？」，放行后再等生成
        Thread.sleep(forTimeInterval: 1.0)
        dismissSystemAlerts()
        Thread.sleep(forTimeInterval: 8)

        // 5) 生成成功后自动切回「成品」Tab；杀进程重开仍直接显示成品，8 方位可切换
        XCTAssertTrue(app.images["resultImage"].waitForExistence(timeout: 15),
                      "生成成功后应自动回到成品 Tab 并显示成品")
        app.terminate()
        app.launch()
        dismissSystemAlerts()
        XCTAssertTrue(app.images["resultImage"].waitForExistence(timeout: 15),
                      "重启后成品 Tab 应直接显示已保存的成品")
        XCTAssertTrue(app.buttons["resultForceUpdate"].waitForExistence(timeout: 5))
        app.buttons["resultAngle-fr45"].tap()
        XCTAssertTrue(app.buttons["resultAngle-fr45"].exists)
    }

    @discardableResult
    private func select(_ rail: String, item: String, app: XCUIApplication, required: Bool = true) -> Bool {
        app.buttons[rail].tap()
        let button = app.buttons["tryOn2DItem-\(item)"]
        guard button.waitForExistence(timeout: required ? 5 : 3) else {
            if required { XCTFail("选择器里应有 \(item)") }
            return false
        }
        button.tap()
        Thread.sleep(forTimeInterval: 0.6) // 等浮层关闭动画结束，避免吞掉下一次 rail 点击
        return true
    }

    private func dismissSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        guard alert.exists else { return }
        for label in ["无线局域网与蜂窝网络", "仅限无线局域网", "允许", "好", "Allow", "OK"] {
            let button = alert.buttons[label]
            if button.exists {
                button.tap()
                Thread.sleep(forTimeInterval: 0.3)
                return
            }
        }
    }
}

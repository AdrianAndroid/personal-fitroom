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

        // 启动就落在 2D 试穿（成品层已撤掉，成品只看画布）
        XCTAssertTrue(app.tabBars.buttons["2D 试穿"].waitForExistence(timeout: 8))

        // 没注入验收单品时跳过（常规测试环境：rail-top 空库也在，必须看选择器里有没有注入项）
        guard app.buttons["rail-top"].waitForExistence(timeout: 8),
              select("rail-top", item: "accept-top", app: app, required: false) else {
            NSLog("[DeviceAcceptance] 未检测到注入的验收素材，跳过")
            return
        }

        // 1) 从选择器逐件点选上衣 / 下装 / 鞋（真实用户操作）
        select("rail-bottom", item: "accept-bottom", app: app)
        select("rail-shoes", item: "accept-shoes", app: app)

        // 2) 选完会自动出图（不需要再点生成），等画布出现服务返回的成品
        XCTAssertTrue(app.images["tryOn2DImage"].waitForExistence(timeout: 30),
                      "选齐单品后应自动出图并显示在画布上")

        // 3) 8 方位可切换
        XCTAssertTrue(app.buttons["angleNext"].waitForExistence(timeout: 5))
        app.buttons["angleNext"].tap()
        XCTAssertTrue(app.buttons["angleCenter"].label.contains("右前45"))

        // 4) 杀进程重开：选中项与成品都还在（成品读 Caches，不进库、不打包）
        app.terminate()
        app.launch()
        dismissSystemAlerts()
        XCTAssertTrue(app.tabBars.buttons["2D 试穿"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.images["tryOn2DImage"].waitForExistence(timeout: 15),
                      "重启后缓存里的成品应直接显示")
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

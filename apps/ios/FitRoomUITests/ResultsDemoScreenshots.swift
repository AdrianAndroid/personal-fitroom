import XCTest

/// 演示取证：用真机真实数据（不 reset）走一遍「试穿 → 成品列表 → 成品详情」，
/// 每一步留一张全屏截图，供验收时直接看效果。
///
/// 前置：手机解锁 + 自动锁定「永不」；mock 服务在跑且 App 里的服务地址指向它。
final class ResultsDemoScreenshots: XCTestCase {
    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testCaptureResultsFlow() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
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

        XCTAssertTrue(app.buttons["angleCenter"].waitForExistence(timeout: 30), "首屏要落在 2D 试穿")

        // 服务地址跟着本机 IP 走：走设置页真实输入（不推文件、不改数据库）
        if let url = ProcessInfo.processInfo.environment["FITROOM_SERVICE_URL"], !url.isEmpty {
            app.buttons["openSettings"].tap()
            let field = app.textFields["settingsBaseURL"]
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            field.tap()
            // 先全选覆盖：只按 delete 的次数容易和真实字符数对不上（光标位置/输入法会吞），
            // 一旦删不干净就会拼出 ...87878787 这种地址
            field.press(forDuration: 1.2)
            if app.menuItems["全选"].waitForExistence(timeout: 2) {
                app.menuItems["全选"].tap()
            } else if app.menuItems["Select All"].waitForExistence(timeout: 2) {
                app.menuItems["Select All"].tap()
            }
            field.typeText(url)
            if (field.value as? String) != url {
                // 兜底：按当前实际内容逐字删再输一次
                let current = (field.value as? String) ?? ""
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 6))
                field.typeText(url)
            }
            XCTAssertEqual(field.value as? String, url, "服务地址要原样写进去")
            app.buttons["完成"].tap()
            XCTAssertTrue(app.buttons["angleCenter"].waitForExistence(timeout: 10))
        }

        // 等这次自动出图收尾：遮罩（250ms 后才出现）先出现再消失。
        // 注意不能直接对「不存在」下期望——遮罩还没出现时那个期望会立刻成立。
        // identifier 会落到内部的进度条/文字上，所以按「任意类型 + identifier」找
        let overlay = app.descendants(matching: .any).matching(identifier: "tryOn2DGeneratingOverlay").firstMatch
        _ = overlay.waitForExistence(timeout: 8)
        let deadline = Date().addingTimeInterval(70)
        while overlay.exists, Date() < deadline {
            usleep(300_000)
        }
        sleep(2)
        attach(app, "01-tryon-canvas")

        app.tabBars.buttons["成品"].tap()
        let stats = app.staticTexts["resultsStats"]
        XCTAssertTrue(stats.waitForExistence(timeout: 10), "成品 Tab 要有「共 N 套」统计")
        sleep(1)
        attach(app, "02-results-list")

        let firstCell = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'resultCell-'")).firstMatch
        guard firstCell.waitForExistence(timeout: 10) else {
            throw XCTSkip("这次出图没有落成品（服务不可达？），列表为空")
        }
        firstCell.tap()
        XCTAssertTrue(app.staticTexts["resultDetailTitle"].waitForExistence(timeout: 10))
        sleep(1)
        attach(app, "03-result-detail")

        // 长按多选：列表里选一套，看批量删除条
        app.buttons["完成"].tap()
        sleep(1)
        firstCell.press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["resultsBatchDelete"].waitForExistence(timeout: 5))
        attach(app, "04-results-multiselect")
    }
}

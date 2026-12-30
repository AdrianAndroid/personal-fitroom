import XCTest

/// 8.8 的 App 侧那半：已经出过成品的组合再被选中，必须**命中缓存、不发新请求**。
/// 另半由 `scripts/verify-results-e2e.sh --expect-no-new-job` 从服务端 jobs 总数上对账。
///
/// 注意：这个用例故意**不带** `-fitroom.ui-tests` —— 它要对账的是主库里真实记录，
/// 换到测试库就没意义了；所以它只做「选一下、看有没有进度遮罩」，不改任何数据。
@MainActor
final class ResultsCacheHitTests: XCTestCase {
    func testCachedComboShowsWithoutNewRequest() throws {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["2D 试穿"].waitForExistence(timeout: 15), "主库启动后应进得了试穿页")
        app.tabBars.buttons["2D 试穿"].tap()

        // 主库里已有成套记录的组合里，选上衣这一件（其余槽位保持当前穿着，命中同签名）
        let rail = app.buttons["rail-top"]
        XCTAssertTrue(rail.waitForExistence(timeout: 10), "缺上衣侧栏")
        rail.tap()

        // 不猜具体是哪件（identifier 里的 id 形态会变），拿面板里第一件上衣即可：
        // 命不命中由服务端 jobs 总数对账判定，不看这件衣服叫什么
        let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "tryOn2DItem-"))
        guard tiles.firstMatch.waitForExistence(timeout: 12) else {
            throw XCTSkip("库里还没有可选的单品，这条要在有真实录入素材的设备上跑")
        }
        let tile = tiles.element(boundBy: 0)
        tile.tap()

        // 命中缓存：不该出现全屏进度遮罩，画布直接是图
        Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(app.otherElements["tryOn2DGeneratingOverlay"].exists,
                       "命中缓存还弹进度遮罩，说明又发了请求")
        XCTAssertTrue(app.images["tryOn2DImage"].waitForExistence(timeout: 10), "画布应有图")

        if app.buttons["pickerClose"].exists { app.buttons["pickerClose"].tap() }
        app.terminate()
    }
}

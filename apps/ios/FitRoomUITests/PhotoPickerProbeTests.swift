import XCTest

/// 任务 8.11b：面板可达性实验——只看「系统相册面板能不能被 XCUITest 看到、点到」，
/// 不带任何断言门槛，跑完把元素树打进日志，人工读结论。
///
/// 为什么先做这个：录入链路的验收要求走真面板（拍板过：不许用夹具充当验收），
/// 但面板是 Apple 的远程视图，元素能不能被读到随系统版本变。这条不成立，
/// 后面 8.15/8.19c 那些用例写了也跑不通。
///
/// 跑法：`-only-testing:FitRoomUITests/PhotoPickerProbeTests`，然后看日志里的 `[Probe]` 行。
@MainActor
final class PhotoPickerProbeTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    func testDumpPhotoPickerTree() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["衣橱"].waitForExistence(timeout: 15), "启动应有三 Tab")
        app.tabBars.buttons["衣橱"].tap()

        let add = app.buttons["wardrobeAdd"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), "衣橱左上角应有 ＋")
        add.tap()
        let garment = app.buttons["wardrobeAddGarment"]
        XCTAssertTrue(garment.waitForExistence(timeout: 8), "popover 里应有「录入衣服」")
        garment.tap()

        // 录入页：点正面槽打开系统面板
        let slot = app.descendants(matching: .any)["importSlot_front"]
        XCTAssertTrue(slot.waitForExistence(timeout: 10), "录入页应有正面槽")
        slot.tap()
        Thread.sleep(forTimeInterval: 3.5)

        let appTree = app.debugDescription
        NSLog("[Probe] ==== app tree 开始 ====")
        for line in appTree.split(separator: "\n") {
            NSLog("[Probe] %@", String(line))
        }
        NSLog("[Probe] ==== app tree 结束（长度 %d）====", appTree.count)

        // 面板若是独立进程，元素不在 app 树里，得单独问
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        NSLog("[Probe] springboard tree 长度 %d", springboard.debugDescription.count)

        let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")
        NSLog("[Probe] photos tree 长度 %d", photos.debugDescription.count)

        // 常见可访问标识探一探，命中就打出来
        let candidates = ["PXGGridLayout-Info", "照片", "Photos", "Cancel", "取消", "Add", "添加", "Done", "完成"]
        for name in candidates {
            let hit = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).count
            NSLog("[Probe] app 内 label=%@ 命中 %d 个", name, hit)
        }
        let cells = app.cells.count
        let images = app.images.count
        let buttons = app.buttons.count
        NSLog("[Probe] 计数 cells=%d images=%d buttons=%d", cells, images, buttons)
    }
}

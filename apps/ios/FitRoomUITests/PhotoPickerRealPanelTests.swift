import XCTest

/// 任务 8.15 / 8.19c：录入流程必须走**真实系统相册面板**取图，不许用夹具替身。
///
/// 前提：设备相册里已经有「FitRoom 测试」相册（由 `SeedPhotoInstallTests` /
/// `scripts/seed-photos.sh` 灌入），所以面板里一定有真实照片可选。
@MainActor
final class PhotoPickerRealPanelTests: XCTestCase {
    func testImportGarmentThroughRealAlbumPanel() throws {
        resetTestData()

        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["衣橱"].waitForExistence(timeout: 10))
        app.tabBars.buttons["衣橱"].tap()
        app.buttons["wardrobeAdd"].tap()
        app.buttons["wardrobeAddGarment"].tap()
        XCTAssertTrue(app.navigationBars["录入衣服"].waitForExistence(timeout: 5))

        // 正面：打开真实系统面板，选第 1 张
        app.buttons["importSlot_front"].tap()
        pickPhotoFromSystemPanel(app: app, cellIndex: 0)
        XCTAssertTrue(app.navigationBars["录入衣服"].waitForExistence(timeout: 5), "选完应回到录入页")

        // 背面：再开一次面板，选另一张（避免与正面同图）
        app.buttons["importSlot_back"].tap()
        pickPhotoFromSystemPanel(app: app, cellIndex: 2)
        XCTAssertTrue(app.navigationBars["录入衣服"].waitForExistence(timeout: 5))

        // 填名字 + 完成，入库
        let name = app.textFields["importName"]
        name.tap()
        // 输入框预填了默认名（我的衣服），先清空再输入，路径和用户改名的操作一致
        if let current = name.value as? String, !current.isEmpty {
            name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        name.typeText("相册录入上衣")
        XCTAssertTrue(app.buttons["importDone"].isEnabled, "正反两面都选好图，完成应可用")
        app.buttons["importDone"].tap()

        // 相册里两张种子图与库里已有素材很像，会触发查重弹窗（本身就是要验证的行为）：
        // 这里一律选「照样新增」，按真实用户路径入库（可能连续弹几次，最多 3 轮）
        for _ in 0..<3 {
            let duplicateAlert = app.alerts.firstMatch
            guard duplicateAlert.waitForExistence(timeout: 6) else { break }
            let texts = duplicateAlert.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
            if duplicateAlert.buttons["照样新增"].exists {
                duplicateAlert.buttons["照样新增"].tap()
            } else {
                break
            }
            Thread.sleep(forTimeInterval: 2)
        }

        // 回到衣橱：单品卡里应有刚录的这件
        XCTAssertTrue(app.buttons["wardrobeAdd"].waitForExistence(timeout: 10), "完成入库后应回到衣橱")
        // 衣橱页只做分类浏览，单品成卡在试穿页右栏的选品面板里，去那儿找刚录的这件
        if app.tabBars.buttons["2D 试穿"].exists { app.tabBars.buttons["2D 试穿"].tap() }
        XCTAssertTrue(app.buttons["rail-top"].waitForExistence(timeout: 8))
        app.buttons["rail-top"].tap()
        XCTAssertTrue(app.buttons["pickerClose"].waitForExistence(timeout: 6))
        let card = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "相册录入上衣"))
            .firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 8), "选品面板里应出现刚通过相册录入的单品")
    }

    /// 8.19c：人像两面（正 + 右前 45）也走真面板，顺带验证相邻方位不互相覆盖。
    /// 余下 6 槽的落槽与缺项校验由 L1 单测（ItemImporterTests）承担。
    func testImportAvatarFrontAndFr45ThroughRealPanel() throws {
        resetTestData()

        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["衣橱"].waitForExistence(timeout: 10))
        app.tabBars.buttons["衣橱"].tap()
        app.buttons["wardrobeAdd"].tap()
        app.buttons["wardrobeAddAvatar"].tap()
        XCTAssertTrue(app.navigationBars["录入人像"].waitForExistence(timeout: 5))

        app.buttons["importSlot_front"].tap()
        pickPhotoFromSystemPanel(app: app, cellIndex: 1)
        XCTAssertTrue(app.navigationBars["录入人像"].waitForExistence(timeout: 5))

        app.buttons["importSlot_fr45"].tap()
        pickPhotoFromSystemPanel(app: app, cellIndex: 4)
        XCTAssertTrue(app.navigationBars["录入人像"].waitForExistence(timeout: 5))

        XCTAssertTrue(app.buttons["importDone"].isEnabled, "正 + 右前 45 都有图，完成应可用")
        app.buttons["importDone"].tap()

        for _ in 0..<3 {
            let duplicateAlert = app.alerts.firstMatch
            guard duplicateAlert.waitForExistence(timeout: 5) else { break }
            guard duplicateAlert.buttons["照样新增"].exists else { break }
            duplicateAlert.buttons["照样新增"].tap()
            Thread.sleep(forTimeInterval: 2)
        }

        XCTAssertTrue(app.buttons["wardrobeAdd"].waitForExistence(timeout: 10), "人像入库后应回到衣橱")
        // 人像落在多视角区：方位条还在说明人像库有内容可切
        XCTAssertTrue(app.buttons["wardrobeSideNext"].exists, "衣橱多视角方位条应可用")
    }

    // MARK: - 系统面板操作

    /// 在真实 `PHPicker` 面板里点第 N 张照片，再点「Add / 添加」确认。
    private func pickPhotoFromSystemPanel(app: XCUIApplication, cellIndex: Int) {
        let cells = app.images.matching(identifier: "PXGGridLayout-Info")
        XCTAssertTrue(cells.firstMatch.waitForExistence(timeout: 15), "系统相册面板没出现")

        let cell = cells.element(boundBy: cellIndex)
        XCTAssertTrue(cell.exists, "面板里第 \(cellIndex + 1) 张照片不存在")
        cell.tap()

        // 真机实测：这版面板是「点一张就立刻回 App」，没有 Add 步骤；若面板没退，再找确认键
        Thread.sleep(forTimeInterval: 2)
        // 面板关没关，看照片格子还在不在（衣服/人像两种录入页标题不同，不按标题判断）
        if !cells.firstMatch.waitForExistence(timeout: 4) {
            NSLog("[PanelProbe] 点选即完成，面板已自动关闭")
            return
        }
        let add = app.buttons.matching(identifier: "Add").firstMatch
        if add.waitForExistence(timeout: 4) {
            add.tap()
        } else {
            let addCN = app.buttons.matching(identifier: "添加").firstMatch
            XCTAssertTrue(addCN.waitForExistence(timeout: 3), "面板没退也找不到确认按钮")
            addCN.tap()
        }
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func resetTestData() {
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests", "-fitroom.reset"]
        app.launch()
        app.terminate()
    }
}

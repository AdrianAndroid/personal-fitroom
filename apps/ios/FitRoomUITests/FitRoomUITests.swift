import XCTest

final class FitRoomUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testChangeGarmentColorSaveOutfitAndRestoreAfterRelaunch() throws {
        resetTestData()
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()

        let hoodie = app.buttons["宽松卫衣"]
        XCTAssertTrue(hoodie.waitForExistence(timeout: 10))
        hoodie.tap()

        let clay = app.buttons["陶土色"]
        XCTAssertTrue(clay.waitForExistence(timeout: 3))
        clay.tap()

        let save = app.buttons["保存为搭配"]
        XCTAssertTrue(save.waitForExistence(timeout: 3))
        save.tap()

        let nameField = app.textFields.firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 3))
        nameField.tap()
        nameField.typeText("UI Look")
        app.alerts.buttons["保存"].tap()

        let outfitsTab = app.tabBars.buttons["搭配"]
        XCTAssertTrue(outfitsTab.waitForExistence(timeout: 3))
        outfitsTab.tap()
        XCTAssertTrue(app.staticTexts["UI Look"].waitForExistence(timeout: 3))

        app.terminate()
        app.launch()

        let restoredHoodie = app.buttons["宽松卫衣"]
        XCTAssertTrue(restoredHoodie.waitForExistence(timeout: 10))
        XCTAssertTrue(restoredHoodie.isSelected)
        XCTAssertTrue(app.buttons["保存当前搭配"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testEditAvatarAndCancelRestoresSummary() throws {
        resetTestData()
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests"]
        app.launch()

        let editAvatar = app.buttons["编辑人偶参数"]
        XCTAssertTrue(editAvatar.waitForExistence(timeout: 10))
        editAvatar.tap()
        XCTAssertTrue(app.navigationBars["我的人偶"].waitForExistence(timeout: 3))
        app.buttons["取消"].tap()
        XCTAssertTrue(app.staticTexts["170 cm · 65 kg · 近似体型"].waitForExistence(timeout: 3))
    }

    @MainActor
    private func resetTestData() {
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.ui-tests", "-fitroom.reset"]
        app.launch()
        app.terminate()
    }
}

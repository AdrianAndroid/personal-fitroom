import XCTest

/// 8.21：灌进「FitRoom 测试」相册的照片要能一次性清理，且不碰用户自己的照片。
///
/// 删除相册是系统动作，会弹一次确认框（由系统相册服务弹出），必须在界面层点掉；
/// 点掉之后由 `scripts/seed-photos.sh` 重新灌入，用「灌入 N 张」日志证明相册确实被删过。
@MainActor
final class SeedAlbumCleanupTests: XCTestCase {
    func testRemoveSeedAlbum() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.remove-album"]
        app.launch()

        Thread.sleep(forTimeInterval: 4)
        confirmDeletionIfAsked(app: app)
        Thread.sleep(forTimeInterval: 4)
        confirmDeletionIfAsked(app: app)

        app.terminate()
    }

    private func confirmDeletionIfAsked(app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for host in [app, springboard] {
            let alert = host.alerts.firstMatch
            guard alert.exists else { continue }
            let texts = alert.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
            NSLog("[Cleanup] 弹窗: %@", texts)
            for label in ["删除", "删除相册", "Delete", "删除照片"] {
                let button = alert.buttons[label]
                if button.exists, button.isHittable {
                    button.tap()
                    NSLog("[Cleanup] 点了「%@」", label)
                    return
                }
            }
        }
    }
}

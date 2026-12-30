import XCTest

/// 任务 8.14 的落地动作：让 App 把容器里的种子图灌进系统相册「FitRoom 测试」。
///
/// 真机没有 `simctl privacy grant`，第一次进相册必然弹系统授权框，只能在界面层点掉；
/// 点过之后系统记住授权，后面 8.15/8.19c 的真实面板用例就不用再处理弹窗了。
@MainActor
final class SeedPhotoInstallTests: XCTestCase {
    func testInstallSeedsIntoPhotoLibrary() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fitroom.seed-photos"]
        app.launch()

        grantPhotoAccessIfAsked(app: app)
        // 灌图是异步的：32 张要写进相册，给足时间
        Thread.sleep(forTimeInterval: 20)

        // 再点一次权限（万一弹窗在灌图中途才出现）
        grantPhotoAccessIfAsked(app: app)
        Thread.sleep(forTimeInterval: 5)

        app.terminate()
        NSLog("[Seed] 灌图用例结束，结论看真机 Documents/Diagnostics/seed.log")
    }

    /// 真机实测：权限弹窗挂在 springboard 上，按钮 identifier 是
    /// `kTCCServicePhotos-allow-button`（label「允许完全访问」），
    /// 用 label 查常常 hittable=false 点不动，所以按 identifier 查、坐标点击。
    private func grantPhotoAccessIfAsked(app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // 弹窗树里同一按钮会嵌套出现多次，必须取 firstMatch
        let allow = springboard.buttons.matching(identifier: "kTCCServicePhotos-allow-button").firstMatch
        if allow.waitForExistence(timeout: 12) {
            allow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            NSLog("[Seed] 点了「允许完全访问」")
            Thread.sleep(forTimeInterval: 2)
        }
        // 兜底：App 内的 alert 形态
        let alertAllow = app.buttons.matching(identifier: "允许完全访问").firstMatch
        if alertAllow.exists, alertAllow.isHittable {
            alertAllow.tap()
            NSLog("[Seed] 在 App 里点了「允许完全访问」")
        }
    }
}

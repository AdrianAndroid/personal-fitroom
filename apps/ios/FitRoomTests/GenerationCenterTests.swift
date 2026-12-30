import XCTest
@testable import FitRoom

/// 5.14 / 5.15 的状态机桩：遮罩什么时候出现/停留多久、取消计数怎么走，
/// 全部由 `GenerationCenter` 决定，所以在这层直接断言时序，比在 UI 层数秒更可靠。
@MainActor
final class GenerationCenterTests: XCTestCase {
    /// 250ms 内结束的请求不该闪一下遮罩
    func testFastFinishDoesNotShowOverlay() async {
        let center = GenerationCenter()
        center.begin(title: "快请求")
        center.end()
        try? await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertFalse(center.isActive, "250ms 内结束不该出现遮罩")
        XCTAssertEqual(center.progress, 0)
    }

    /// 过了 250ms 遮罩出现；结束后至少再留 400ms 才收
    func testOverlayStaysAtLeast400ms() async {
        let center = GenerationCenter()
        center.begin(title: "慢请求")
        try? await Task.sleep(nanoseconds: 350_000_000)
        XCTAssertTrue(center.isActive, "超过 250ms 遮罩应已出现")

        center.end()
        XCTAssertTrue(center.isActive, "刚结束时应在最短停留窗口内，不能立刻消失")
        try? await Task.sleep(nanoseconds: 600_000_000)
        XCTAssertFalse(center.isActive, "最短停留过后应收起")
    }

    /// 5.15：试穿页靠 `cancelRequested` 计数接住「取消」，每按一次加一
    func testCancelIncrementsCounter() {
        let center = GenerationCenter()
        XCTAssertEqual(center.cancelRequested, 0)
        center.cancel()
        center.cancel()
        XCTAssertEqual(center.cancelRequested, 2, "每按一次取消都要加一，才能被 onChange 接住")
    }

    /// 结束后的进度归零，避免下一次生成从上次的位置起跳
    func testProgressResetsAfterEnd() async {
        let center = GenerationCenter()
        center.begin(title: "有进度")
        center.update(progress: 0.8)
        XCTAssertEqual(center.progress, 0.8, accuracy: 0.001)
        center.end()
        try? await Task.sleep(nanoseconds: 600_000_000)
        XCTAssertEqual(center.progress, 0, accuracy: 0.001)
    }
}

import XCTest
@testable import FitRoom

/// 任务 8.6：出图诊断日志滚动保留最后 200 条
final class TryOnDiagnosticsTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("diag-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private var logURL: URL { dir.appendingPathComponent("Diagnostics/tryon.log") }

    func testRollsAt200KeepingNewest() throws {
        for i in 1...210 {
            TryOnDiagnostics.log("line-\(i)", to: logURL)
        }
        let lines = try String(contentsOf: logURL, encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: true)
        XCTAssertEqual(lines.count, TryOnDiagnostics.maxLines)
        XCTAssertTrue(lines.first!.contains("line-11"), "最旧应是第 11 条：\(lines.first!)")
        XCTAssertTrue(lines.last!.contains("line-210"))
    }

    func testRecentReturnsNewestSlice() throws {
        for i in 1...5 { TryOnDiagnostics.log("e-\(i)", to: logURL) }
        let text = TryOnDiagnostics.recent(3, from: logURL)
        let lines = text.split(separator: "\n")
        XCTAssertEqual(lines.count, 3)
        XCTAssertTrue(lines.last!.contains("e-5"))
        XCTAssertFalse(text.contains("e-2"))
    }

    func testRecentOnMissingFileIsEmpty() {
        XCTAssertEqual(TryOnDiagnostics.recent(10, from: logURL.appendingPathComponent("nope.log")), "")
    }

    func testCreatesDiagnosticsDirectory() throws {
        XCTAssertFalse(FileManager.default.fileExists(atPath: logURL.deletingLastPathComponent().path))
        TryOnDiagnostics.log("first", to: logURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: logURL.path))
    }
}

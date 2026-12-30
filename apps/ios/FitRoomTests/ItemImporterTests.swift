import XCTest
import UIKit
@testable import FitRoom

/// 8.18：槽位归属由 L1 单测兜住 —— 直接喂 `ImportImage`，断言正面图落正面槽、
/// 相邻方位不互相覆盖。真面板用例（UI 层）只覆盖「选到一张能入库」这条主路。
final class ItemImporterTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("ItemImporterTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root { try? FileManager.default.removeItem(at: root) }
    }

    /// 正 + 背两张图各自落到自己的方位文件，内容不串
    func testFrontAndBackLandInOwnSlot() throws {
        let front = Self.png(color: .red)
        let back = Self.png(color: .blue)

        _ = try ItemImporter(root: root).save(ImportDraft(
            kind: .garment,
            slot: .top,
            name: "测试上衣",
            images: [
                ImportImage(fileName: "whatever.jpg", data: front, angle: .front),
                ImportImage(fileName: "another.jpg", data: back, angle: .back)
            ]
        ))

        let folder = try onlyFolder("items").appendingPathComponent("views")
        let frontData = try Data(contentsOf: folder.appendingPathComponent("front.jpg"))
        let backData = try Data(contentsOf: folder.appendingPathComponent("back.jpg"))
        XCTAssertFalse(frontData.isEmpty)
        XCTAssertFalse(backData.isEmpty)
        XCTAssertNotEqual(frontData, backData, "正面与背面不能是同一份数据")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("fr45.jpg").path))
    }

    /// 相邻方位（正 + 右前 45）各写各的文件，45° 不覆盖正面
    func testAdjacentAnglesDoNotOverwrite() throws {
        _ = try ItemImporter(root: root).save(ImportDraft(
            kind: .avatar,
            slot: nil,
            name: "我的人像",
            images: [
                ImportImage(fileName: "a.png", data: Self.png(color: .green), angle: .front),
                ImportImage(fileName: "b.png", data: Self.png(color: .purple), angle: .frontRight45)
            ]
        ))

        let folder = try onlyFolder("avatars").appendingPathComponent("views")
        let front = try Data(contentsOf: folder.appendingPathComponent("front.jpg"))
        let fr45 = try Data(contentsOf: folder.appendingPathComponent("fr45.jpg"))
        XCTAssertNotEqual(front, fr45, "右前 45 不能把正面图盖掉")
    }

    /// 一张图都没给方位 → 报「至少选一张图」，不落半成品目录
    func testNoAnglesThrows() throws {
        XCTAssertThrowsError(try ItemImporter(root: root).save(ImportDraft(
            kind: .garment,
            slot: .top,
            name: "空草稿",
            images: [ImportImage(fileName: "x.jpg", data: Self.png(color: .gray), angle: nil)]
        ))) { error in
            XCTAssertEqual((error as? ImportError)?.errorDescription, ImportError.noImages.errorDescription)
        }
        let items = (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("items").path)) ?? []
        XCTAssertTrue(items.isEmpty, "失败不该留下素材目录")
    }

    /// 素材目录名是 id 去掉 `user:` 前缀后的 UUID，测试里按「唯一子目录」取，避免重抄命名规则
    private func onlyFolder(_ parent: String) throws -> URL {
        let dir = root.appendingPathComponent(parent)
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(names.count, 1, "\(parent) 下应只有一条记录")
        return dir.appendingPathComponent(names[0])
    }

    private static func png(color: UIColor) -> Data {
        let size = CGSize(width: 40, height: 40)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            color.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
        return image.pngData() ?? Data()
    }
}

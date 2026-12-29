import XCTest
import UIKit
@testable import FitRoom

/// 成品记录模型：字段缺省要让旧数据也能读，标题只由单品名拼
final class SavedResultTests: XCTestCase {
    func testDecodeWithoutUpdatedAtFallsBackToCreatedAt() throws {
        let json = """
        {"id":"9C0A2A6E-1111-4A1D-9F3E-2E1B0C7D4A55","title":"米白上衣 · 牛仔下装","createdAt":780000000,
         "avatarID":"user:avatar-1","garments":{"top":"user:t1","bottom":"user:b1"},"signature":"s0000000000000001"}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let result = try decoder.decode(SavedResult.self, from: Data(json.utf8))
        XCTAssertEqual(result.updatedAt, result.createdAt)
        XCTAssertFalse(result.isLegacy)
        XCTAssertEqual(result.garments["top"], "user:t1")
    }

    func testTitleJoinsGarmentNamesInSlotOrder() {
        XCTAssertEqual(SavedResult.title(names: ["米白上衣", "牛仔下装"]), "米白上衣 · 牛仔下装")
        XCTAssertEqual(SavedResult.title(names: ["白色上衣"]), "白色上衣")
    }

    func testTitleFallsBackWhenNothingNamed() {
        XCTAssertEqual(SavedResult.title(names: []), "未命名搭配")
    }
}

/// 一套成品 = 一条记录 + 一个独立目录；写一半失败不能破坏旧图
@MainActor
final class ResultStoreTests: XCTestCase {
    private var ids: [UUID] = []

    override func tearDown() {
        for id in ids { ResultStore.delete(id: id) }
        ids = []
        super.tearDown()
    }

    private func makeID() -> UUID {
        let id = UUID()
        ids.append(id)
        return id
    }

    private func jpeg(_ color: UIColor) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 18))
        let image = renderer.image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 12, height: 18))
        }
        return image
    }

    func testWriteThenReadAllAngles() throws {
        let id = makeID()
        var payload: [TryOn2DViewAngle: Data] = [:]
        for angle in TryOn2DViewAngle.allCases { payload[angle] = jpeg(.gray).jpegData(compressionQuality: 0.9)! }

        let written = try ResultStore.write(images: payload, id: id)
        XCTAssertEqual(written, TryOn2DViewAngle.allCases.count)
        XCTAssertEqual(ResultStore.completeness(of: id), .complete)
        XCTAssertNotNil(ResultStore.image(id: id, angle: .front))
        XCTAssertGreaterThan(ResultStore.bytes(of: ResultStore.directory(for: id)), 0)
    }

    func testPartialSetIsReportedAsPartial() throws {
        let id = makeID()
        try ResultStore.write(images: [.front: jpeg(.blue).jpegData(compressionQuality: 0.9)!,
                                       .back: jpeg(.red).jpegData(compressionQuality: 0.9)!], id: id)
        guard case .partial(let angles) = ResultStore.completeness(of: id) else {
            return XCTFail("两个方位应当被判为不完整")
        }
        XCTAssertEqual(Set(angles), Set([.front, .back]))
    }

    func testReplaceOverwritesOldImagesAndKeepsDirectory() throws {
        let id = makeID()
        try ResultStore.write(images: [.front: jpeg(.gray).jpegData(compressionQuality: 0.9)!,
                                       .back: jpeg(.gray).jpegData(compressionQuality: 0.9)!], id: id)
        let first = ResultStore.imageData(id: id, angle: .front)

        try ResultStore.replace(images: [.front: jpeg(.green).jpegData(compressionQuality: 0.9)!], id: id)
        XCTAssertNotEqual(ResultStore.imageData(id: id, angle: .front), first)
        // 覆盖是整目录替换：旧的多余方位不残留
        XCTAssertNil(ResultStore.imageData(id: id, angle: .back))
        XCTAssertEqual(ResultStore.completeness(of: id), .partial([.front]))
    }

    func testDeleteRemovesOnlyThatRecord() throws {
        let keep = makeID()
        let drop = makeID()
        try ResultStore.write(images: [.front: jpeg(.gray).jpegData(compressionQuality: 0.9)!], id: keep)
        try ResultStore.write(images: [.front: jpeg(.gray).jpegData(compressionQuality: 0.9)!], id: drop)

        ResultStore.delete(id: drop)
        XCTAssertEqual(ResultStore.completeness(of: drop), .missing)
        XCTAssertEqual(ResultStore.completeness(of: keep), .partial([.front]))
    }

    func testOrphansAreIgnoredByTotalBytesAndCanBeCleaned() throws {
        let kept = makeID()
        let orphan = makeID()
        try ResultStore.write(images: [.front: jpeg(.gray).jpegData(compressionQuality: 0.9)!], id: kept)
        try ResultStore.write(images: [.front: jpeg(.gray).jpegData(compressionQuality: 0.9)!], id: orphan)

        let known: Set<UUID> = [kept]
        // 真机上 Documents 解析成 /private/var/...，与 directory(for:) 的前缀不逐字相同，
        // 所以按目录名（uuid）比对，语义仍是「孤儿列表含这条、不含那条」
        let orphanNames = ResultStore.orphans(knownIDs: known).map(\.lastPathComponent)
        XCTAssertTrue(orphanNames.contains(orphan.uuidString), "孤儿应被列出：\(orphanNames)")
        XCTAssertFalse(orphanNames.contains(kept.uuidString))

        let referencedBytes = ResultStore.totalBytes(of: [kept])
        XCTAssertLessThan(referencedBytes, ResultStore.totalBytes(of: [kept, orphan]))

        let freed = ResultStore.deleteOrphans(knownIDs: known)
        XCTAssertGreaterThan(freed, 0)
        XCTAssertEqual(ResultStore.completeness(of: orphan), .missing)
        XCTAssertEqual(ResultStore.completeness(of: kept), .partial([.front]))
    }

    func testNoFrontImageIsRejectedByViewModel() {
        let model = StudioViewModel(store: InMemoryStore())
        XCTAssertThrowsError(try model.saveResult(
            signature: "s-test-nofront",
            title: "只有背面",
            avatarID: nil,
            garments: [:],
            images: [.back: jpeg(.gray)]
        )) { error in
            XCTAssertEqual(error as? ResultStoreError, .noFrontImage)
        }
    }

    /// 同一套组合再出一次图：覆盖同一条记录，不新增第二条
    func testSameSignatureOverwritesInsteadOfAppending() throws {
        let model = StudioViewModel(store: InMemoryStore())
        let first = try model.saveResult(
            signature: "s-test-overwrite",
            title: "米白上衣 · 牛仔下装",
            avatarID: "user:a1",
            garments: ["top": "user:t1"],
            images: [.front: jpeg(.gray)]
        )
        ids.append(first.id)
        XCTAssertEqual(model.results.count, 1)

        let again = try model.saveResult(
            signature: "s-test-overwrite",
            title: "米白上衣 · 牛仔下装（重新生成）",
            avatarID: "user:a1",
            garments: ["top": "user:t1"],
            images: [.front: jpeg(.green)]
        )
        XCTAssertEqual(model.results.count, 1)
        XCTAssertEqual(again.id, first.id)
        XCTAssertEqual(again.title, "米白上衣 · 牛仔下装（重新生成）")
        XCTAssertGreaterThanOrEqual(again.updatedAt, first.createdAt)
    }

    /// 旧版迁入的历史成品不参与命中：同样的签名也不会被它顶掉
    func testLegacyRecordIsNotHitBySignature() throws {
        let model = StudioViewModel(store: InMemoryStore())
        let legacy = SavedResult(
            title: "历史成品 · 12-30 01:12",
            createdAt: Date(timeIntervalSince1970: 780000000),
            updatedAt: Date(timeIntervalSince1970: 780000000),
            avatarID: nil,
            garments: [:],
            signature: "s-test-legacy",
            isLegacy: true
        )
        model.replaceResultsForTesting([legacy])
        XCTAssertNil(model.result(matchingSignature: "s-test-legacy"))

        let fresh = try model.saveResult(
            signature: "s-test-legacy",
            title: "米白上衣",
            avatarID: nil,
            garments: ["top": "user:t1"],
            images: [.front: jpeg(.gray)]
        )
        ids.append(fresh.id)
        XCTAssertNotEqual(fresh.id, legacy.id)
        XCTAssertEqual(model.results.count, 2)
    }

    /// 批量删：删成功的从列表移除，图目录一起没
    func testBatchDeleteRemovesRecordsAndDirectories() throws {
        let model = StudioViewModel(store: InMemoryStore())
        let a = try model.saveResult(signature: "s-test-a", title: "A", avatarID: nil,
                                     garments: [:], images: [.front: jpeg(.gray)])
        let b = try model.saveResult(signature: "s-test-b", title: "B", avatarID: nil,
                                     garments: [:], images: [.front: jpeg(.blue)])
        let outcome = model.deleteResults(ids: [a.id, b.id])
        XCTAssertEqual(outcome.deleted, 2)
        XCTAssertEqual(outcome.failed, 0)
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertEqual(ResultStore.completeness(of: a.id), .missing)
        XCTAssertEqual(ResultStore.completeness(of: b.id), .missing)
    }
}

/// 只替换持久化这一个外部依赖，其余走真实实现
final class InMemoryStore: FitRoomPersisting {
    private(set) var snapshot: LocalSnapshot?

    func load() throws -> LocalSnapshot? { snapshot }
    func save(_ snapshot: LocalSnapshot) throws { self.snapshot = snapshot }
}

/// 组合签名：同一套选择任何入口都算同一个值，颜色不参与，空槽是 `-`
@MainActor
final class TryOnSignatureTests: XCTestCase {
    func testSameSelectionSameSignature() {
        let a = TryOn2DLibrary.signature(top: "user:t1", bottom: "user:b1", shoes: "user:s1",
                                         bag: nil, eyewear: nil, avatar: "user:a1")
        let b = TryOn2DLibrary.signature(top: "user:t1", bottom: "user:b1", shoes: "user:s1",
                                         bag: nil, eyewear: nil, avatar: "user:a1")
        XCTAssertEqual(a, b)
        XCTAssertTrue(a.hasPrefix("s"))
    }

    func testEmptySlotsUsePlaceholderAndChangeSignature() {
        let withoutBag = TryOn2DLibrary.signature(top: "user:t1", bottom: "user:b1", shoes: "user:s1",
                                                  bag: nil, eyewear: nil, avatar: "user:a1")
        let withBag = TryOn2DLibrary.signature(top: "user:t1", bottom: "user:b1", shoes: "user:s1",
                                               bag: "user:bag1", eyewear: nil, avatar: "user:a1")
        XCTAssertNotEqual(withoutBag, withBag)
    }

    func testSlotOrderIsFixed() {
        // 上装与下装互换后签名必须变（顺序参与了哈希）
        let one = TryOn2DLibrary.signature(top: "user:t1", bottom: "user:b1", shoes: "user:s1",
                                           bag: nil, eyewear: nil, avatar: "user:a1")
        let swapped = TryOn2DLibrary.signature(top: "user:b1", bottom: "user:t1", shoes: "user:s1",
                                               bag: nil, eyewear: nil, avatar: "user:a1")
        XCTAssertNotEqual(one, swapped)
    }
}

/// 结构指纹：同一张图距离 0，且能区分明显不同的图
final class ImageFingerprintTests: XCTestCase {
    private func image(_ draw: (CGContext) -> Void) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 64, height: 96)).image { context in
            draw(context.cgContext)
        }
    }

    func testSameImageHasZeroDistance() {
        let base = image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 96))
            UIColor.black.setFill()
            ctx.fill(CGRect(x: 16, y: 20, width: 32, height: 56))
        }
        let same = image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 96))
            UIColor.black.setFill()
            ctx.fill(CGRect(x: 16, y: 20, width: 32, height: 56))
        }
        XCTAssertEqual(ImageFingerprint.make(base).distance(to: ImageFingerprint.make(same)), 0)
    }

    func testVeryDifferentImagesAreFarApart() {
        let left = image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 96))
            UIColor.black.setFill()
            ctx.fill(CGRect(x: 4, y: 4, width: 28, height: 40))
        }
        let right = image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 96))
            UIColor.black.setFill()
            ctx.fill(CGRect(x: 32, y: 52, width: 28, height: 40))
        }
        XCTAssertGreaterThan(ImageFingerprint.make(left).distance(to: ImageFingerprint.make(right)),
                             DuplicateFinder.threshold)
    }
}

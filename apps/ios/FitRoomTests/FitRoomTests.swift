import XCTest
import UIKit
@testable import FitRoom

final class AvatarProfileTests: XCTestCase {
    func testDefaultProfileIsValid() throws {
        XCTAssertNoThrow(try AvatarProfile.default.validate())
    }

    func testParameterBoundaries() throws {
        XCTAssertNoThrow(try AvatarProfile(heightCm: 140, weightKg: 40, waist: -1, shoulder: 1).validate())
        XCTAssertNoThrow(try AvatarProfile(heightCm: 210, weightKg: 200, waist: 1, shoulder: -1).validate())
        XCTAssertThrowsError(try AvatarProfile(heightCm: 139.9).validate()) {
            XCTAssertEqual($0 as? AvatarValidationError, .invalidHeight)
        }
        XCTAssertThrowsError(try AvatarProfile(weightKg: 200.1).validate()) {
            XCTAssertEqual($0 as? AvatarValidationError, .invalidWeight)
        }
        XCTAssertThrowsError(try AvatarProfile(waist: 1.01).validate()) {
            XCTAssertEqual($0 as? AvatarValidationError, .invalidWaist)
        }
        XCTAssertThrowsError(try AvatarProfile(shoulder: -1.01).validate()) {
            XCTAssertEqual($0 as? AvatarValidationError, .invalidShoulder)
        }
    }

    func testUnknownSchemaIsRejected() throws {
        let json = """
        {"schemaVersion":99,"heightCm":170,"weightKg":65,"waist":0,"shoulder":0}
        """
        XCTAssertThrowsError(try JSONDecoder().decode(AvatarProfile.self, from: Data(json.utf8)))
    }
}

final class GarmentDomainTests: XCTestCase {
    /// 包里没有内置单品，测试自带夹具，避免依赖模拟器沙盒里有没有录过东西
    private func asset(_ id: String, _ slot: GarmentSlot, _ name: String = "我的测试单品",
                       color: String = "paper") -> GarmentAsset {
        GarmentAsset(id: id, name: name, detail: "", slot: slot, style: .basicTee,
                     textureID: "", defaultColorID: color)
    }

    func testEveryCatalogAssetHasValidSlotAndColor() {
        // 空库是合法状态：衣橱内容只来自我的录入，第一次安装就是空的
        for asset in GarmentCatalog.all {
            XCTAssertFalse(asset.name.isEmpty)
            XCTAssertEqual(GarmentCatalog.asset(id: asset.id), asset)
            XCTAssertTrue(GarmentColor.all.contains { $0.id == asset.defaultColorID })
        }
    }

    @MainActor
    func testReplacingAndRemovingSlotsAreIndependent() throws {
        let store = try makeTemporaryStore()
        let model = StudioViewModel(store: store)
        model.select(asset("user:bottom1", .bottom, "我的裤子"))
        let originalBottom = model.selection(for: .bottom)
        let newTop = asset("user:top1", .top, "我的上衣")
        model.select(newTop)
        XCTAssertEqual(model.selection(for: .top)?.assetID, newTop.id)
        XCTAssertEqual(model.selection(for: .bottom), originalBottom)

        // 换上装（不同默认色）也不该动下装
        model.select(asset("user:top2", .top, "我的另一件", color: "black"))
        XCTAssertEqual(model.selection(for: .top)?.colorID, "black")
        XCTAssertEqual(model.selection(for: .bottom), originalBottom)

        model.remove(.shoes)
        XCTAssertNil(model.selection(for: .shoes))
        XCTAssertNotNil(model.selection(for: .top))
        XCTAssertNotNil(model.selection(for: .bottom))
    }

    func testViewAngleCyclesClockwise() {
        XCTAssertEqual(TryOn2DViewAngle.allCases.count, 8)
        XCTAssertEqual(TryOn2DViewAngle.front.next, .frontRight45)
        XCTAssertEqual(TryOn2DViewAngle.front.previous, .frontLeft45)
        XCTAssertEqual(TryOn2DViewAngle.back.next, .backLeft45)

        var angle = TryOn2DViewAngle.front
        for _ in 0..<8 { angle = angle.next }
        XCTAssertEqual(angle, .front, "连点 8 次应回到原方位")

        let cells = TryOn2DViewAngle.allCases.map { "\($0.compassCell.row)-\($0.compassCell.column)" }
        XCTAssertEqual(Set(cells).count, 8, "罗盘落点不能重叠")
    }

    @MainActor
    func testAccessorySlotsDoNotTouchClothingSlots() throws {
        let store = try makeTemporaryStore()
        let model = StudioViewModel(store: store)
        let tee = asset("user:tee", .top, "我的T恤")
        model.select(tee)
        let before = model.selection(for: .top)

        let bag = asset("user:bag", .bag, "我的包")
        model.select(bag)
        XCTAssertEqual(model.selection(for: .bag)?.assetID, bag.id)
        XCTAssertEqual(model.selection(for: .top), before)

        let glasses = asset("user:glasses", .eyewear, "我的眼镜")
        model.select(glasses)
        XCTAssertEqual(model.selection(for: .eyewear)?.assetID, glasses.id)
        XCTAssertEqual(model.selection(for: .top), before)
        XCTAssertNotNil(model.selection(for: .bag))

        model.remove(.bag)
        XCTAssertNil(model.selection(for: .bag))
        XCTAssertEqual(model.selection(for: .eyewear)?.assetID, glasses.id)
        XCTAssertEqual(model.selection(for: .top), before)
    }

    func testCameraStateIsBounded() {
        var camera = CameraState()
        for _ in 0..<100 { camera.zoom(scale: 10) }
        XCTAssertEqual(camera.distance, 1.75, accuracy: 0.0001)
        for _ in 0..<100 { camera.zoom(scale: 0.1) }
        XCTAssertEqual(camera.distance, 4.8, accuracy: 0.0001)

        for _ in 0..<100 { camera.orbit(deltaX: 0, deltaY: -100) }
        XCTAssertEqual(camera.pitch, -0.12, accuracy: 0.0001)
        for _ in 0..<100 { camera.orbit(deltaX: 0, deltaY: 100) }
        XCTAssertEqual(camera.pitch, 0.65, accuracy: 0.0001)
    }
}

@MainActor
final class LocalPersistenceTests: XCTestCase {
    func testDraftAndOutfitsSurviveReload() throws {
        let store = try makeTemporaryStore()
        let first = StudioViewModel(store: store)
        let top = GarmentAsset(id: "user:top", name: "我的上衣", detail: "", slot: .top,
                               style: .basicTee, textureID: "", defaultColorID: "clay")
        first.select(top)
        var profile = first.profile
        profile.heightCm = 182
        profile.weightKg = 78
        try first.saveProfile(profile)
        first.camera.yaw = 0.42
        first.camera.distance = 2.7
        first.flush()

        let outfitID = first.saveCurrentOutfit(name: "周末休闲")
        first.flush()

        let second = StudioViewModel(store: store)
        XCTAssertEqual(second.profile.heightCm, 182)
        XCTAssertEqual(second.profile.weightKg, 78)
        XCTAssertEqual(second.selection(for: .top)?.assetID, top.id)
        XCTAssertEqual(second.selection(for: .top)?.colorID, "clay")
        XCTAssertEqual(second.camera.yaw, 0.42, accuracy: 0.0001)
        XCTAssertEqual(second.outfits.count, 1)
        XCTAssertEqual(second.currentOutfitID, outfitID)
        XCTAssertEqual(second.outfits.first?.name, "周末休闲")
    }

    func testDeleteOutfitKeepsCurrentGarments() throws {
        let store = try makeTemporaryStore()
        let model = StudioViewModel(store: store)
        let id = model.saveCurrentOutfit(name: "测试")
        let outfit = try XCTUnwrap(model.outfits.first { $0.id == id })
        let selections = model.selections

        model.delete(outfit)
        model.flush()

        XCTAssertTrue(model.outfits.isEmpty)
        XCTAssertNil(model.currentOutfitID)
        XCTAssertEqual(model.selections, selections)
    }

    func testUnknownSchemaDoesNotFallBackSilently() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = JSONLocalStore(directory: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = store.fileURL
        try Data("{\"schemaVersion\":999}".utf8).write(to: url)
        XCTAssertThrowsError(try store.load())
    }
}

private func makeTemporaryStore() throws -> JSONLocalStore {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    return JSONLocalStore(directory: directory)
}

/// 搭配 / 成片：自动命名、成片持久化、v1 老文件迁移
final class OutfitShotTests: XCTestCase {
    @MainActor
    func testSaveSelectionAsOutfitUsesAutoName() throws {
        let store = try makeTemporaryStore()
        let model = StudioViewModel(store: store)
        XCTAssertTrue(model.outfits.isEmpty)

        model.select(GarmentAsset(id: "user:top", name: "我的上衣", detail: "", slot: .top,
                                  style: .basicTee, textureID: "", defaultColorID: "paper"))
        model.select(GarmentAsset(id: "user:bottom", name: "我的裤子", detail: "", slot: .bottom,
                                  style: .straightJeans, textureID: "", defaultColorID: "denim"))
        model.select(GarmentAsset(id: "user:shoes", name: "我的鞋", detail: "", slot: .shoes,
                                  style: .sneakers, textureID: "", defaultColorID: "snow"))

        let id = model.saveSelectionAsOutfit()
        XCTAssertEqual(model.outfits.count, 1)
        XCTAssertEqual(model.currentOutfitID, id)
        XCTAssertFalse(model.outfits[0].name.isEmpty, "自动命名要有内容")

        // 再存一次是另开一条，不覆盖
        model.saveSelectionAsOutfit()
        XCTAssertEqual(model.outfits.count, 2)

        model.flush()
        let reloaded = StudioViewModel(store: store)
        XCTAssertEqual(reloaded.outfits.count, 2)
        XCTAssertFalse(reloaded.sortedOutfits.first?.name.isEmpty ?? true)
    }

    @MainActor
    func testLegacySnapshotWithShotsStillLoads() throws {
        let store = try makeTemporaryStore()
        let model = StudioViewModel(store: store)
        model.flush()

        // 老版本文件里带 shots 段（以及 v1 的 schemaVersion），成片层撤掉后要能静默忽略
        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: store.fileURL)) as! [String: Any]
        json["shots"] = [["id": "X", "name": "老成片", "folder": "gt-jn-af1", "angle": "front"]]
        let legacy = try JSONSerialization.data(withJSONObject: json)
        try legacy.write(to: store.fileURL)

        let reloaded = StudioViewModel(store: store)
        XCTAssertNil(reloaded.storageWarning, "老文件带 shots 也要能读，不报警")
        XCTAssertEqual(reloaded.outfits.count, model.outfits.count)
    }
}

/// 设置：写进快照、缺字段回落、老文件没有 settings 段也能读
@MainActor
final class SettingsPersistenceTests: XCTestCase {
    func testSettingsPersistAcrossReload() throws {
        let store = try makeTemporaryStore()
        let model = StudioViewModel(store: store)
        XCTAssertFalse(model.settings.onlyCompatibleByDefault, "默认不套过滤")
        XCTAssertTrue(model.settings.showStandInHints)

        model.setOnlyCompatibleByDefault(true)
        model.setShowStandInHints(false)
        model.setDefaultAngle(.left)

        let reloaded = StudioViewModel(store: store)
        XCTAssertTrue(reloaded.settings.onlyCompatibleByDefault)
        XCTAssertFalse(reloaded.settings.showStandInHints)
        XCTAssertEqual(reloaded.settings.defaultAngle, .left)
    }

    func testMissingSettingsSectionFallsBackToDefaults() throws {
        let store = try makeTemporaryStore()
        let model = StudioViewModel(store: store)
        model.setDefaultAngle(.back)
        model.flush()

        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: store.fileURL)) as! [String: Any]
        json.removeValue(forKey: "settings")
        try JSONSerialization.data(withJSONObject: json).write(to: store.fileURL)

        let reloaded = StudioViewModel(store: store)
        XCTAssertNil(reloaded.storageWarning, "缺 settings 段不该报错")
        XCTAssertEqual(reloaded.settings, .default)
    }

    func testAppSettingsDecodesPartialObject() throws {
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data("{\"showStandInHints\":false}".utf8))
        XCTAssertFalse(settings.showStandInHints)
        XCTAssertFalse(settings.onlyCompatibleByDefault)
        XCTAssertEqual(settings.defaultAngle, .front)
    }

}

// MARK: - 阶段 1：录入优先的资源模型与仓库

final class ItemRepositoryTests: XCTestCase {
    private func temporaryLibrary() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fitroom-library-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func writeUserItem(_ root: URL, id: String, kind: WardrobeKind, slot: GarmentSlot?, angles: [String]) throws {
        let folder = root
            .appendingPathComponent(kind == .avatar ? "avatars" : "items")
            .appendingPathComponent(id.replacingOccurrences(of: "user:", with: ""))
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("views"), withIntermediateDirectories: true)
        var views: [String: ItemView] = [:]
        for angle in angles {
            let url = folder.appendingPathComponent("views").appendingPathComponent("\(angle).jpg")
            try Data([0xFF, 0xD8, 0xFF, 0xD9]).write(to: url)
            views[angle] = ItemView(path: "views/\(angle).jpg")
        }
        let item = WardrobeItem(
            id: id,
            source: .user,
            kind: kind,
            slot: slot,
            name: "我的测试单品",
            textureID: nil,
            views: views,
            createdAt: Date()
        )
        let data = try JSONEncoder.fitRoom.encode(item)
        try data.write(to: folder.appendingPathComponent("item.json"))
    }

    func testUserLibraryItemsAreReadFromDisk() throws {
        let root = try temporaryLibrary()
        try writeUserItem(root, id: "user:AAA", kind: .garment, slot: .top, angles: ["front"])
        let repo = ItemRepository(libraryRoot: root)

        XCTAssertEqual(repo.allItems().count, 1, "只有我录入的 1 件，没有内置兜底")
        XCTAssertEqual(repo.stats.garments, 1)

        let mine = try XCTUnwrap(repo.item(id: "user:AAA"))
        XCTAssertTrue(mine.isFrontOnly)
        XCTAssertEqual(repo.source(of: mine).isWritable, true)

        // UI 桥：我的单品也要能被旧页面看到（桥用去前缀的 legacy id）
        XCTAssertTrue(repo.garments.contains { $0.id == "AAA" })
        XCTAssertNotNil(repo.imageURL(for: mine, angle: .front))
    }

    func testMissingAngleFallsBackToClosest() throws {
        let root = try temporaryLibrary()
        try writeUserItem(root, id: "user:BBB", kind: .avatar, slot: nil, angles: ["front"])
        let repo = ItemRepository(libraryRoot: root)
        let mine = try XCTUnwrap(repo.item(id: "user:BBB"))

        let left = try XCTUnwrap(repo.imageURL(for: mine, angle: .left))
        XCTAssertEqual(left.angle, .front, "只有正面时，取侧面应退回正面并告知")
    }

}

// MARK: - 阶段 5 前置：解析基线（864 组合全覆盖，改解析逻辑前先跑这条）

@MainActor
// MARK: - 阶段 3/4：导入与「我的人像」

final class ImportPipelineTests: XCTestCase {
    private func temporaryLibrary() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fitroom-import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var jpegStub: Data { Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0xFF, 0xD9]) }

    // 文件名猜方位
    func testFileNameAngleHints() {
        XCTAssertEqual(AngleAssigner.suggest(fileName: "front.jpg"), .front)
        XCTAssertEqual(AngleAssigner.suggest(fileName: "bl45.JPG"), .backLeft45, "长词优先，不能被 back 抢走")
        XCTAssertEqual(AngleAssigner.suggest(fileName: "IMG_1234.jpg"), nil)
        XCTAssertEqual(AngleAssigner.suggest(fileName: "正面.png"), .front)
        XCTAssertEqual(AngleAssigner.suggest(fileName: "左前45.jpg"), .frontLeft45)
    }

    // 名字能猜的按名字，剩下的按规范顺序补
    func testAssignKeepsHintsAndFillsRemaining() {
        let assigned = AngleAssigner.assign(fileNames: ["back.jpg", "IMG_1.jpg", "IMG_2.jpg"])
        XCTAssertEqual(assigned[0], .back)
        XCTAssertEqual(assigned[1], .front, "空位从规范顺序第一个补")
        XCTAssertEqual(assigned[2], .frontLeft45)
    }

    // 同一个方位不能被两张图占了
    func testAssignAvoidsDuplicateAngles() {
        let assigned = AngleAssigner.assign(fileNames: ["front.jpg", "front2.jpg"])
        XCTAssertEqual(assigned[0], .front)
        XCTAssertNotEqual(assigned[1], .front)
        XCTAssertNotNil(assigned[1])
    }

    // 导入真的落盘，并且能被仓库读回来
    func testImporterWritesAndRepositoryReads() throws {
        let root = try temporaryLibrary()
        let images = [
            ImportImage(fileName: "front.jpg", data: jpegStub, angle: .front),
            ImportImage(fileName: "back.jpg", data: jpegStub, angle: .back),
            ImportImage(fileName: "skip.jpg", data: jpegStub, angle: nil)
        ]
        let draft = ImportDraft(kind: .garment, slot: .top, name: "我的蓝衬衫", images: images)
        let item = try ItemImporter(root: root).save(draft)

        XCTAssertTrue(item.id.hasPrefix("user:"))
        XCTAssertEqual(item.views.keys.sorted(), ["back", "front"], "「不导入」的那张不该落盘")

        let repo = ItemRepository(libraryRoot: root)
        let reloaded = try XCTUnwrap(repo.item(id: item.id))
        XCTAssertEqual(reloaded.name, "我的蓝衬衫")
        XCTAssertEqual(reloaded.slot, .top)
        XCTAssertEqual(repo.stats.garments, 1)

        let front = try XCTUnwrap(repo.imageURL(for: reloaded, angle: .front))
        XCTAssertTrue(FileManager.default.fileExists(atPath: front.url.path))
    }

    func testImporterRejectsBadDraft() throws {
        let root = try temporaryLibrary()
        let importer = ItemImporter(root: root)
        XCTAssertThrowsError(try importer.save(ImportDraft(kind: .garment, slot: .top, name: " ", images: [])))
        XCTAssertThrowsError(try importer.save(ImportDraft(kind: .garment, slot: .top, name: "x", images: [])))
        XCTAssertThrowsError(try importer.save(ImportDraft(kind: .garment, slot: nil, name: "x",
                                                          images: [ImportImage(fileName: "a.jpg", data: jpegStub, angle: .front)])))
    }

    // 人像：设置里切换后要持久，且缺方位能退
    @MainActor
    func testAvatarSelectionPersists() throws {
        let root = try temporaryLibrary()
        let avatar = try ItemImporter(root: root).save(ImportDraft(
            kind: .avatar,
            slot: nil,
            name: "我",
            images: [ImportImage(fileName: "front.jpg", data: jpegStub, angle: .front)]
        ))
        XCTAssertTrue(avatar.isFrontOnly)

        let store = try makeTemporaryStore()
        let model = StudioViewModel(store: store)
        // 包里没有内置人偶：没有用户录入时就不该自动选中任何人
        if let builtin = ItemRepository.shared.avatars().first {
            XCTAssertEqual(model.selectedAvatar?.id, builtin.id)
        }

        model.setAvatar(WardrobeItem(id: avatar.id, source: .user, kind: .avatar, name: "我",
                                    views: avatar.views, createdAt: Date()))
        XCTAssertEqual(model.settings.avatarIDRaw, avatar.id)
        XCTAssertEqual(StudioViewModel(store: store).settings.avatarIDRaw, avatar.id)
    }
}

// MARK: - 成品缓存（Caches/tryon/<本地签名>）

final class TryOn2DCacheTests: XCTestCase {
    private func jpeg(_ size: CGFloat = 40) -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let image = renderer.image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: size, height: size))
        }
        return image.jpegData(compressionQuality: 0.9)!
    }

    override func tearDown() {
        TryOn2DCache.clear()
        super.tearDown()
    }

    func testSignatureIsStableAndSensitiveToSelection() {
        let a = TryOn2DCache.signature(avatar: "user:a", top: "t1", bottom: "b1",
                                       shoes: "s1", bag: nil, eyewear: nil)
        XCTAssertEqual(a, TryOn2DCache.signature(avatar: "user:a", top: "t1", bottom: "b1",
                                                 shoes: "s1", bag: nil, eyewear: nil))
        XCTAssertTrue(a.hasPrefix("s"))
        XCTAssertEqual(a.count, 17, "签名固定 17 字符，目录名可预测")

        let withBag = TryOn2DCache.signature(avatar: "user:a", top: "t1", bottom: "b1",
                                             shoes: "s1", bag: "bag_x", eyewear: nil)
        let otherAvatar = TryOn2DCache.signature(avatar: "user:b", top: "t1", bottom: "b1",
                                                 shoes: "s1", bag: nil, eyewear: nil)
        XCTAssertNotEqual(a, withBag, "加包必须是另一套")
        XCTAssertNotEqual(a, otherAvatar, "换人像必须是另一套")
    }

    func testStoreReadBackAndStats() {
        let signature = "stestcache01"
        XCTAssertFalse(TryOn2DCache.hasSet(signature))
        XCTAssertTrue(TryOn2DCache.store(signature, angle: .front, data: jpeg()))
        XCTAssertTrue(TryOn2DCache.hasSet(signature))
        XCTAssertNotNil(TryOn2DCache.image(signature, angle: .front))

        let stats = TryOn2DCache.stats
        XCTAssertEqual(stats.sets, 1)
        XCTAssertEqual(stats.images, 1)
        XCTAssertGreaterThan(stats.megabytes, 0)
    }

    func testMissingAngleFallsBackToFront() {
        let signature = "stestcache02"
        XCTAssertTrue(TryOn2DCache.store(signature, angle: .front, data: jpeg()))
        XCTAssertNotNil(TryOn2DCache.image(signature, angle: .back), "只有正面时切到背面要给正面")
        XCTAssertNil(TryOn2DCache.image("stestcache03", angle: .back), "一张都没有就给 nil")
    }

    func testClearRemovesAllSets() {
        XCTAssertTrue(TryOn2DCache.store("stestcache04", angle: .front, data: jpeg()))
        XCTAssertTrue(TryOn2DCache.store("stestcache05", angle: .front, data: jpeg()))
        XCTAssertEqual(TryOn2DCache.stats.sets, 2)
        XCTAssertEqual(TryOn2DCache.clear(), 2)
        XCTAssertEqual(TryOn2DCache.stats.sets, 0)
        XCTAssertEqual(TryOn2DCache.stats.images, 0)
    }

}

// MARK: - 快照兼容：老文件必须读得回来

final class LocalSnapshotCompatibilityTests: XCTestCase {
    private func decode(_ json: String) throws -> LocalSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(LocalSnapshot.self, from: Data(json.utf8))
    }

    /// 回归：老快照的 selections 是「对象」形态（枚举做 key），之前整份读失败 → 弹「本地数据无法读取」
    func testLegacySnapshotWithObjectSelectionsLoads() throws {
        let legacy = """
        {"schemaVersion": 2,
         "draft": {"profile": {"schemaVersion": 1, "heightCm": 170, "weightKg": 65, "waist": 0.75, "shoulder": 0},
                   "selections": {"top": {"assetID": "user:t", "colorID": "paper"},
                                  "bottom": {"assetID": "user:b", "colorID": "paper"},
                                  "shoes": {"assetID": "user:s", "colorID": "paper"}},
                   "camera": {"yaw": 0, "pitch": 0.08, "distance": 2.5},
                   "currentOutfitID": null},
         "outfits": [],
         "results": [],
         "settings": {"defaultAngleRaw": "front", "avatarIDRaw": "user:a",
                      "serviceBaseURLRaw": "http://192.168.1.8:8787"}}
        """
        let snapshot = try decode(legacy)
        XCTAssertEqual(snapshot.draft.selections[.top]?.assetID, "user:t")
        XCTAssertEqual(snapshot.draft.selections.count, 3)
        XCTAssertEqual(snapshot.settings.serviceBaseURLRaw, "http://192.168.1.8:8787")
    }

    /// 老文件带已撤掉的 results 段，也不该挡着读
    func testSnapshotIgnoresRemovedResultsSection() throws {
        let legacy = """
        {"schemaVersion": 2,
         "draft": {"profile": {"schemaVersion": 1, "heightCm": 170, "weightKg": 65, "waist": 0.75, "shoulder": 0},
                   "selections": {"top": {"assetID": "user:t", "colorID": "paper"}},
                   "camera": {"yaw": 0, "pitch": 0.08, "distance": 2.5},
                   "currentOutfitID": null},
         "outfits": [],
         "results": [{"id": "11111111-1111-4111-8111-111111111111", "title": "旧成品",
                      "avatarID": "user:a", "garmentIDs": ["t"], "updatedAt": "2026-12-27T15:00:00Z"}],
         "settings": {}}
        """
        let snapshot = try decode(legacy)
        XCTAssertEqual(snapshot.draft.selections[.top]?.assetID, "user:t")
        XCTAssertTrue(snapshot.results.isEmpty, "更早版本的成品结构读不动，整段丢弃，不能让整份快照失败")
    }

    /// App 自己写出去的快照必须能自己读回来
    func testSnapshotRoundTripKeepsSelections() throws {
        var draft = StudioDraft.default
        draft.selections = [.top: GarmentSelection(assetID: "user:t", colorID: "paper")]
        let snapshot = LocalSnapshot(draft: draft, outfits: [])

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(LocalSnapshot.self, from: encoder.encode(snapshot))
        XCTAssertEqual(decoded.draft.selections[.top]?.assetID, "user:t")
    }

    /// 真的读不回来时，坏文件要先备份，别被下一次自动保存覆盖掉
    func testBrokenFileIsBackedUpBeforeGivingUp() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fitroom-broken-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = JSONLocalStore(directory: dir)
        try Data("{ 这不是 json".utf8).write(to: store.fileURL)

        XCTAssertThrowsError(try store.load())

        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(names.filter { $0.contains(".bak-") }.count, 1, "坏文件要留 .bak 备份")
    }
}

// MARK: - 出图服务的地址解析

final class TryOn2DServiceConfigTests: XCTestCase {
    func testBaseURLTrimsSpacesAndTrailingSlashes() {
        XCTAssertEqual(TryOn2DService.baseURL(from: "  http://192.168.1.8:8787/  ")?.absoluteString,
                       "http://192.168.1.8:8787")
        XCTAssertEqual(TryOn2DService.baseURL(from: "http://127.0.0.1:8787///")?.absoluteString,
                       "http://127.0.0.1:8787")
    }

    func testBaseURLRejectsEmptyAndSchemaless() {
        XCTAssertNil(TryOn2DService.baseURL(from: ""))
        XCTAssertNil(TryOn2DService.baseURL(from: "   "))
        XCTAssertNil(TryOn2DService.baseURL(from: "192.168.1.8:8787"))
    }
}

// MARK: - 包里零素材：单品只来自我的录入

@MainActor
final class EmptyLibraryTests: XCTestCase {
    func testHardcodedBuiltinItemsAreGone() {
        for id in ["top_gray_tshirt", "bottom_jeans", "shoes_af1", "bag_tabby26", "outer_blue_jacket"] {
            XCTAssertNil(GarmentCatalog.asset(id: id), "\(id) 是已删掉的内置单品")
        }
    }

    func testNoFakePlaceholderThumbnail() {
        XCTAssertNil(ItemRepository.shared.thumbnail(legacyID: "not-an-item"),
                     "没有真实录入时不能返回假缩略图")
    }

    func testDefaultSelectionsOnlyPointToExistingItems() {
        for (slot, selection) in GarmentCatalog.defaultSelections {
            XCTAssertNotNil(GarmentCatalog.asset(id: selection.assetID), "\(slot) 指向了不存在的单品")
        }
    }

    func testTryOn2DOptionsAreNotSeededFromBundle() {
        for slot in [TryOn2DSlot.top, .bottom, .shoes, .bag, .eyewear] {
            for asset in TryOn2DLibrary.options(for: slot) {
                XCTAssertFalse(asset.id.hasPrefix("seed:"), "包里不该还有内置单品")
            }
        }
    }
}

// MARK: - 成品只认记录（不认签名目录）

@MainActor
final class TryOn2DResolutionTests: XCTestCase {
    private var ids: [UUID] = []

    override func tearDown() {
        let model = StudioViewModel(store: InMemoryStore())
        if !ids.isEmpty { model.deleteResults(ids: ids) }
        ids = []
        super.tearDown()
    }

    func testResolveIsMissingWithoutRecord() {
        let resolution = TryOn2DLibrary.resolve(top: "t", bottom: "b", shoes: "s",
                                                bag: nil, eyewear: nil, avatar: "user:a")
        XCTAssertFalse(resolution.isAvailable)
        XCTAssertNil(resolution.folder)
    }

    /// 记录 id 是 UUID，图目录名就是它；组合签名只当索引，不再当目录名
    func testResolutionFolderIsRecordID() throws {
        let model = StudioViewModel(store: InMemoryStore())
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8))
        let image = renderer.image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        let record = try model.saveResult(signature: "s-unit-folder", title: "测试成品", avatarID: nil,
                                          garments: [:], images: [.front: image])
        ids.append(record.id)

        XCTAssertNotNil(model.result(matchingSignature: "s-unit-folder"))
        XCTAssertEqual(TryOn2DLibrary.resultCount(), model.results.count)
        XCTAssertNotNil(ResultStore.image(id: record.id, angle: .front),
                        "成品图要落在 Results/<记录 id>/ 里")
    }
}

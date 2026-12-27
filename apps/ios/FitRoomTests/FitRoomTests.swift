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
    func testEveryCatalogAssetHasValidSlotAndColor() {
        for asset in GarmentCatalog.all {
            XCTAssertFalse(asset.name.isEmpty)
            XCTAssertEqual(GarmentCatalog.asset(id: asset.id), asset)
            XCTAssertTrue(GarmentColor.all.contains { $0.id == asset.defaultColorID })
        }
        XCTAssertEqual(Set(GarmentCatalog.all.map(\.slot)), Set(GarmentSlot.allCases))
    }

    @MainActor
    func testReplacingAndRemovingSlotsAreIndependent() throws {
        let store = try makeTemporaryStore()
        let model = StudioViewModel(store: store)
        let originalBottom = model.selection(for: .bottom)
        let newTop = try XCTUnwrap(GarmentCatalog.asset(id: "top_green_hoodie"))

        model.select(newTop)
        XCTAssertEqual(model.selection(for: .top)?.assetID, newTop.id)
        XCTAssertEqual(model.selection(for: .bottom), originalBottom)

        model.setColor(GarmentColor(id: "black", name: "黑色", hex: "#242629"), for: .top)
        XCTAssertEqual(model.selection(for: .top)?.colorID, "black")
        XCTAssertEqual(model.selection(for: .bottom), originalBottom)

        model.remove(.shoes)
        XCTAssertNil(model.selection(for: .shoes))
        XCTAssertNotNil(model.selection(for: .top))
        XCTAssertNotNil(model.selection(for: .bottom))
    }

    func testEverySlotHasAtLeastOneBuiltInAsset() {
        XCTAssertEqual(GarmentSlot.allCases.count, 6)
        for slot in GarmentSlot.allCases {
            XCTAssertFalse(
                GarmentCatalog.assets(for: slot).isEmpty,
                "类别 \(slot.displayName) 没有内置单品，界面会空白"
            )
        }
    }

    /// 真实素材靠 bundle 内的图集/缩略图，缺任一文件都会退化成纯色/占位图
    @MainActor
    func testEveryAssetTextureIsBundled() {
        XCTAssertEqual(GarmentCatalog.all.count, 18)
        for asset in GarmentCatalog.all {
            XCTAssertNotNil(
                GarmentTextures.thumbnail(asset.textureID),
                "缺少缩略图 \(asset.textureID)-thumb.jpg"
            )
            XCTAssertNotNil(
                GarmentTextures.atlas(asset.textureID),
                "缺少图集或无法解码 \(asset.textureID)-atlas.jpg"
            )
        }
    }


    @MainActor
    func testEveryTryOn2DComboIsBundled() {
        let combos = TryOn2DLibrary.allCombos
        XCTAssertEqual(combos.count, 54, "2D 试穿组合数应为 (4 上衣 + 2 外套)×3×3=54")
        XCTAssertEqual(TryOn2DLibrary.options(for: .top).count, 4)
        XCTAssertEqual(TryOn2DLibrary.options(for: .outerwear).count, 2)
        XCTAssertEqual(TryOn2DLibrary.options(for: .bottom).count, 3)
        XCTAssertEqual(TryOn2DLibrary.options(for: .shoes).count, 3)
        XCTAssertEqual(TryOn2DLibrary.options(for: .bag).count, 3)
        XCTAssertEqual(TryOn2DLibrary.options(for: .eyewear).count, 3)
        for combo in combos {
            XCTAssertNotNil(
                TryOn2DLibrary.image(folder: combo.folderName, angle: .front),
                "2D 组合缺图或无法解码：\(combo.image)"
            )
            XCTAssertNotNil(GarmentCatalog.asset(id: combo.top), "组合引用了不存在的上衣 \(combo.top)")
            XCTAssertNotNil(GarmentCatalog.asset(id: combo.bottom), "组合引用了不存在的下装 \(combo.bottom)")
            XCTAssertNotNil(GarmentCatalog.asset(id: combo.shoes), "组合引用了不存在的鞋 \(combo.shoes)")
        }
        XCTAssertNotNil(TryOn2DLibrary.combo(top: "top_gray_tshirt", bottom: "bottom_jeans", shoes: "shoes_af1"))
    }

    @MainActor
    func testResolvePicksAccessoryImages() {
        // 包 × 上装：牛仔 + AF1 基座，直接命中
        let baggy = TryOn2DLibrary.resolve(
            top: "top_green_hoodie", bottom: "bottom_jeans", shoes: "shoes_af1",
            bag: "bag_tabby26", eyewear: nil
        )
        XCTAssertEqual(baggy.folder, "bagfit-tabby26-gh")
        XCTAssertNil(baggy.note, "基座一致时不该有替身提示")

        // 同一个包配卡其裤：仍给包的效果图，但必须提示下装是替身
        let standIn = TryOn2DLibrary.resolve(
            top: "top_green_hoodie", bottom: "bottom_tan_trousers", shoes: "shoes_af1",
            bag: "bag_tabby26", eyewear: nil
        )
        XCTAssertEqual(standIn.folder, "bagfit-tabby26-gh")
        XCTAssertTrue(standIn.note?.contains("牛仔裤") == true, "应提示下装是替身，实际：\(String(describing: standIn.note))")

        // 长背带包 + 卡其裤：下装能精确命中，上装是灰色短袖替身
        let b28 = TryOn2DLibrary.resolve(
            top: "top_vest", bottom: "bottom_tan_trousers", shoes: "shoes_af1",
            bag: "bag_brooklyn28", eyewear: nil
        )
        XCTAssertEqual(b28.folder, "b28-tt-af1")
        XCTAssertTrue(b28.note?.contains("上装") == true)

        // 长背带包 + 牛仔：包×上装那张更准（上装精确命中），优先它
        let b28Jeans = TryOn2DLibrary.resolve(
            top: "top_vest", bottom: "bottom_jeans", shoes: "shoes_af1",
            bag: "bag_brooklyn28", eyewear: nil
        )
        XCTAssertEqual(b28Jeans.folder, "bagfit-brooklyn28-ve")
        XCTAssertNil(b28Jeans.note)

        // 眼镜：只有 gt-jn-af1 这一套基座有图
        let glasses = TryOn2DLibrary.resolve(
            top: "top_gray_tshirt", bottom: "bottom_jeans", shoes: "shoes_af1",
            bag: nil, eyewear: "eyewear_aviator"
        )
        XCTAssertEqual(glasses.folder, "accessories/eyewear-aviator")

        // 眼镜配别的上装：没有效果图，回落净搭配并提示
        let noGlasses = TryOn2DLibrary.resolve(
            top: "top_vest", bottom: "bottom_jeans", shoes: "shoes_af1",
            bag: nil, eyewear: "eyewear_aviator"
        )
        XCTAssertEqual(noGlasses.folder, "ve-jn-af1")
        XCTAssertTrue(noGlasses.note?.contains("净搭配") == true)

        // 外套属于上装维度
        let outer = TryOn2DLibrary.resolve(
            top: "outer_olive_trench", bottom: "bottom_jeans", shoes: "shoes_af1",
            bag: nil, eyewear: nil
        )
        XCTAssertEqual(outer.folder, "ot-jn-af1")
        XCTAssertTrue(outer.note?.contains("内搭") == true)
    }

    @MainActor
    func testIsExactFiltersStandInCombos() {
        // 包 + 牛仔 + AF1：包×上装就是实拍，全部上装都算「能直接出图」
        for top in ["top_gray_tshirt", "top_vest", "outer_blue_jacket"] {
            XCTAssertTrue(
                TryOn2DLibrary.isExact(
                    top: top, bottom: "bottom_jeans", shoes: "shoes_af1",
                    bag: "bag_tabby26", eyewear: nil
                ),
                "\(top) 配 tabby26 应该有实拍"
            )
        }
        // 包 + 卡其裤：只有包×上装能出，但下装是替身 → 不算精确
        XCTAssertFalse(
            TryOn2DLibrary.isExact(
                top: "top_vest", bottom: "bottom_tan_trousers", shoes: "shoes_af1",
                bag: "bag_tabby26", eyewear: nil
            )
        )
        // 眼镜只有 gt-jn-af1 是实拍
        XCTAssertTrue(
            TryOn2DLibrary.isExact(
                top: "top_gray_tshirt", bottom: "bottom_jeans", shoes: "shoes_af1",
                bag: nil, eyewear: "eyewear_wayfarer"
            )
        )
        XCTAssertFalse(
            TryOn2DLibrary.isExact(
                top: "top_vest", bottom: "bottom_jeans", shoes: "shoes_af1",
                bag: nil, eyewear: "eyewear_wayfarer"
            )
        )
        // 包 + 眼镜没有叠加图
        XCTAssertFalse(
            TryOn2DLibrary.isExact(
                top: "top_gray_tshirt", bottom: "bottom_jeans", shoes: "shoes_af1",
                bag: "bag_tabby26", eyewear: "eyewear_wayfarer"
            )
        )
        // 净搭配永远算实拍
        XCTAssertTrue(
            TryOn2DLibrary.isExact(
                top: "top_green_hoodie", bottom: "bottom_orange_shorts", shoes: "shoes_dunk_low",
                bag: nil, eyewear: nil
            )
        )
    }

    /// 八方位图靠 scripts/sync-8views.sh 同步，未同步时跳过（不让本地缺图把测试判红）
    @MainActor
    func testEveryTryOn2DComboHasEightViewImages() throws {
        let root = try XCTUnwrap(Bundle.main.resourceURL).appendingPathComponent("Views")
        guard FileManager.default.fileExists(atPath: root.path) else {
            throw XCTSkip("八方位图未同步，先跑 ./scripts/sync-8views.sh")
        }
        for combo in TryOn2DLibrary.allCombos {
            for angle in TryOn2DViewAngle.allCases where !angle.isFront {
                let url = root
                    .appendingPathComponent(combo.folderName)
                    .appendingPathComponent("\(angle.fileName).jpg")
                XCTAssertTrue(
                    FileManager.default.fileExists(atPath: url.path),
                    "缺 \(combo.folderName)/\(angle.fileName).jpg"
                )
                XCTAssertNotNil(
                    TryOn2DLibrary.image(for: combo, angle: angle),
                    "方位图无法解码：\(combo.folderName)/\(angle.fileName).jpg"
                )
            }
        }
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
        let tee = try XCTUnwrap(GarmentCatalog.asset(id: "top_gray_tshirt"))
        model.select(tee)
        let before = model.selection(for: .top)

        let bag = try XCTUnwrap(GarmentCatalog.asset(id: "bag_tabby26"))
        model.select(bag)
        XCTAssertEqual(model.selection(for: .bag)?.assetID, bag.id)
        XCTAssertEqual(model.selection(for: .top), before)

        let glasses = try XCTUnwrap(GarmentCatalog.asset(id: "eyewear_wayfarer"))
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
        let top = try XCTUnwrap(GarmentCatalog.asset(id: "top_green_hoodie"))
        first.select(top)
        first.setColor(.find("clay"), for: .top)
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

        let id = model.saveSelectionAsOutfit()
        XCTAssertEqual(model.outfits.count, 1)
        XCTAssertEqual(model.currentOutfitID, id)
        XCTAssertEqual(model.outfits[0].name, "灰色短袖 · 牛仔裤 · 白色 AF1")

        // 再存一次是另开一条，不覆盖
        model.saveSelectionAsOutfit()
        XCTAssertEqual(model.outfits.count, 2)

        model.flush()
        let reloaded = StudioViewModel(store: store)
        XCTAssertEqual(reloaded.outfits.count, 2)
        XCTAssertEqual(reloaded.sortedOutfits.first?.name, "灰色短袖 · 牛仔裤 · 白色 AF1")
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

/// 「只有一个选项」的回归：配件不该锁死衣服槽位
@MainActor
final class PickerAvailabilityTests: XCTestCase {
    func testGarmentComboIsExactWithoutAccessories() {
        XCTAssertTrue(
            TryOn2DLibrary.isExact(top: "top_green_hoodie", bottom: "bottom_tan_trousers", shoes: "shoes_dunk_low", bag: nil, eyewear: nil),
            "净搭配存在就该能直接出图"
        )
    }

    /// 这条记录的是「为什么选择器过滤时必须把配件剥掉」：
    /// 一旦带上眼镜，同一套净搭配就不再算精确命中，衣服槽位会被全部过滤掉
    func testEyewearTurnsSameComboInexact() {
        XCTAssertFalse(
            TryOn2DLibrary.isExact(
                top: "top_green_hoodie",
                bottom: "bottom_tan_trousers",
                shoes: "shoes_dunk_low",
                bag: nil,
                eyewear: "eyewear_wayfarer"
            )
        )
    }

    func testAccessoryAvailabilityIgnoresCurrentGarments() {
        XCTAssertTrue(TryOn2DLibrary.hasAnyImage(bag: "bag_tabby26"))
        XCTAssertTrue(TryOn2DLibrary.hasAnyImage(bag: "bag_swing_zip"))
        XCTAssertTrue(TryOn2DLibrary.hasAnyImage(eyewear: "eyewear_wayfarer"))
        XCTAssertTrue(TryOn2DLibrary.hasAnyImage(eyewear: "eyewear_clubmaster"))
        XCTAssertFalse(TryOn2DLibrary.hasAnyImage(bag: "top_gray_tshirt"))
        XCTAssertFalse(TryOn2DLibrary.hasAnyImage(eyewear: "bottom_jeans"))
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

    func testBundleStatsAreReal() {
        let stats = TryOn2DLibrary.bundleStats
        XCTAssertGreaterThan(stats.images, 600, "包内应带上 648 张八方位图")
        XCTAssertGreaterThan(stats.folders, 60)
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

    func testSeedItemsComeFromJSONNotHardcoded() throws {
        // 干净 root：未播种时才走种子兜底（真机沙盒已播种，不能用默认 root）
        let repo = ItemRepository(libraryRoot: try temporaryLibrary())
        XCTAssertEqual(repo.seed.items().count, 19, "18 件单品 + 1 个内置人像")
        XCTAssertEqual(repo.avatars().count, 1)
        XCTAssertEqual(GarmentCatalog.all.count, 18)
        XCTAssertNotNil(GarmentCatalog.asset(id: "top_gray_tshirt"))
        XCTAssertEqual(repo.item(id: "top_gray_tshirt")?.id, "seed:top_gray_tshirt", "裸 id 要能归一化")
    }

    func testSeedImageURLsResolve() throws {
        let repo = ItemRepository(libraryRoot: try temporaryLibrary())
        let avatar = try XCTUnwrap(repo.avatars().first)
        let front = try XCTUnwrap(repo.imageURL(for: avatar, angle: .front))
        XCTAssertTrue(FileManager.default.fileExists(atPath: front.url.path))
        XCTAssertEqual(front.angle, .front)

        let top = try XCTUnwrap(repo.item(id: "top_gray_tshirt"))
        let back = try XCTUnwrap(top.view(.back))
        XCTAssertEqual(back.crop, .right, "背面是图集右半")
        XCTAssertNotNil(repo.imageURL(for: top, relativePath: back.path))
    }

    func testUserLibraryItemsAreReadFromDisk() throws {
        let root = try temporaryLibrary()
        try writeUserItem(root, id: "user:AAA", kind: .garment, slot: .top, angles: ["front"])
        let repo = ItemRepository(libraryRoot: root)

        XCTAssertEqual(repo.allItems().count, 20, "种子 19 + 我的 1")
        XCTAssertEqual(repo.stats.garments, 1)
        XCTAssertFalse(repo.stats.seeded, "没播种时种子作为兜底参与查询")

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

    func testEmptyLibraryFallsBackToBuiltin() throws {
        let root = try temporaryLibrary()
        let repo = ItemRepository(libraryRoot: root)
        XCTAssertEqual(repo.allItems().count, 19, "删掉 Library/ 就是纯内置测试版")
        XCTAssertEqual(repo.stats.total, 0)
    }
}

// MARK: - 阶段 5 前置：解析基线（864 组合全覆盖，改解析逻辑前先跑这条）

@MainActor
final class ResolveBaselineTests: XCTestCase {
    private var tops: [String] { ids(.top) }
    private var bottoms: [String] { ids(.bottom) }
    private var shoes: [String] { ids(.shoes) }
    private var bags: [String?] { [nil] + ids(.bag).map { $0 } }
    private var eyewears: [String?] { [nil] + ids(.eyewear).map { $0 } }

    private func ids(_ slot: GarmentSlot) -> [String] {
        GarmentCatalog.assets(for: slot).map { ItemRepository.legacyID($0.id) }
    }

    /// 1) 没有任何配件时，54 个净搭配必须都精确命中自己的目录
    func testPlainCombosAllExact() {
        var checked = 0
        for top in tops { for bottom in bottoms { for shoe in shoes {
            let r = TryOn2DLibrary.resolve(top: top, bottom: bottom, shoes: shoe, bag: nil, eyewear: nil)
            let expected = [top, bottom, shoe].compactMap { TryOn2DLibrary.code(for: $0) }.joined(separator: "-")
            XCTAssertEqual(r.folder, expected)
            XCTAssertTrue(r.exact, "\(expected) 应当精确命中")
            checked += 1
        } } }
        XCTAssertEqual(checked, 36, "4 上装 × 3 下装 × 3 鞋；外套另算")
    }

    /// 2) 眼镜只在「灰短袖+牛仔裤+白 AF1」基座上有图
    func testEyewearOnlyOnBaseOutfit() {
        for eyewear in ids(.eyewear) {
            let onBase = TryOn2DLibrary.resolve(top: "top_gray_tshirt", bottom: "bottom_jeans",
                                                shoes: "shoes_af1", bag: nil, eyewear: eyewear)
            XCTAssertEqual(onBase.folder, "accessories/eyewear-\(TryOn2DLibrary.code(for: eyewear) ?? "")")
            XCTAssertNotNil(TryOn2DLibrary.code(for: eyewear))
            XCTAssertTrue(onBase.exact)

            let elsewhere = TryOn2DLibrary.resolve(top: "top_green_hoodie", bottom: "bottom_jeans",
                                                   shoes: "shoes_af1", bag: nil, eyewear: eyewear)
            XCTAssertEqual(elsewhere.folder, "gh-jn-af1")
            XCTAssertFalse(elsewhere.exact, "别的上装戴眼镜只能给净搭配，并提示替身")
            XCTAssertNotNil(elsewhere.note)
        }
    }

    /// 3) 包：牛仔裤+AF1 走 bagfit 精确；长背带包走 b28；其它下装仍给 bagfit 但要提示
    func testBagRules() {
        for bag in ids(.bag) {
            let precise = TryOn2DLibrary.resolve(top: "top_gray_tshirt", bottom: "bottom_jeans",
                                                 shoes: "shoes_af1", bag: bag, eyewear: nil)
            if bag == "bag_brooklyn28" {
                XCTAssertEqual(precise.folder, "b28-jn-af1", "长背带包在上装为灰短袖时用自己的图")
            } else {
                XCTAssertTrue(precise.folder?.hasPrefix("bagfit-") == true)
            }
            XCTAssertTrue(precise.exact, "\(bag) 在基座下装应当精确")
        }

        // 长背带包：只在「下装不是牛仔裤」时才轮到 b28；牛仔裤会被上面的 bagfit 抢先
        let strap = TryOn2DLibrary.resolve(top: "top_gray_tshirt", bottom: "bottom_tan_trousers",
                                           shoes: "shoes_af1", bag: "bag_brooklyn28", eyewear: nil)
        XCTAssertTrue(strap.folder?.hasPrefix("b28-") == true)
        XCTAssertEqual(strap.folder, "b28-tt-af1")

        // 牛仔裤：长背带包有自己的 b28-jn-af1，应当优先于 bagfit（原来被 bagfit 抢先，8 张图闲置）
        let strapOnJeans = TryOn2DLibrary.resolve(top: "top_gray_tshirt", bottom: "bottom_jeans",
                                                   shoes: "shoes_af1", bag: "bag_brooklyn28", eyewear: nil)
        XCTAssertEqual(strapOnJeans.folder, "b28-jn-af1")
        XCTAssertTrue(strapOnJeans.exact)

        let offBase = TryOn2DLibrary.resolve(top: "top_gray_tshirt", bottom: "bottom_tan_trousers",
                                            shoes: "shoes_af1", bag: "bag_tabby26", eyewear: nil)
        XCTAssertNotNil(offBase.folder)
        XCTAssertFalse(offBase.exact)
        XCTAssertNotNil(offBase.note)
    }

    /// 4) 全组合扫一遍：不允许出现 missing，也不允许「包+镜」被判成精确
    func testNoMissingAcrossAllCombos() {
        var missing = 0
        var exactWithBagAndEyewear = 0
        for top in tops { for bottom in bottoms { for shoe in shoes {
            for bag in bags { for eyewear in eyewears {
                let r = TryOn2DLibrary.resolve(top: top, bottom: bottom, shoes: shoe, bag: bag, eyewear: eyewear)
                if r.folder == nil { missing += 1 }
                if r.exact, bag != nil, eyewear != nil { exactWithBagAndEyewear += 1 }
            } }
        } } }
        XCTAssertEqual(missing, 0, "864 组合里每一套都至少有图可看")
        XCTAssertEqual(exactWithBagAndEyewear, 0, "没有「包+镜」的整图，不能标成精确")
    }
}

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
        let builtin = try XCTUnwrap(ItemRepository.shared.avatars().first)
        XCTAssertEqual(model.selectedAvatar?.id, builtin.id, "默认是内置测试人偶")

        model.setAvatar(WardrobeItem(id: avatar.id, source: .user, kind: .avatar, name: "我",
                                    views: avatar.views, createdAt: Date()))
        XCTAssertEqual(model.settings.avatarIDRaw, avatar.id)
        XCTAssertEqual(StudioViewModel(store: store).settings.avatarIDRaw, avatar.id)
    }
}

// MARK: - 示例素材＝首次启动代填的一次录入

final class SeedBootstrapTests: XCTestCase {
    private func temporaryLibrary() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("fitroom-seed-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testFirstLaunchMaterializesSeedsIntoMyLibrary() throws {
        let root = try temporaryLibrary()
        let repo = ItemRepository(libraryRoot: root)
        XCTAssertFalse(repo.isSeeded)

        let written = SeedBootstrap.runIfNeeded(repo: repo)
        XCTAssertEqual(written, 19, "18 件单品 + 1 个人像")
        XCTAssertTrue(repo.isSeeded)

        // 播种后只读我的库，不再叠加种子
        XCTAssertEqual(repo.allItems().count, 19)
        XCTAssertTrue(repo.allItems().allSatisfy { $0.source == .user })
        XCTAssertEqual(repo.stats.garments, 18)
        XCTAssertEqual(repo.stats.avatars, 1)

        // 图真的拷进来了
        let top = try XCTUnwrap(repo.item(id: "user:top_gray_tshirt"))
        let url = try XCTUnwrap(repo.imageURL(for: top, angle: .front))
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.url.path))
        XCTAssertTrue(url.url.path.contains("/Library/") || url.url.path.contains(root.lastPathComponent))

        // 再跑一次不会重复播种
        XCTAssertEqual(SeedBootstrap.runIfNeeded(repo: repo), 0)
    }

    func testDeletedSeedItemDoesNotComeBack() throws {
        let root = try temporaryLibrary()
        let repo = ItemRepository(libraryRoot: root)
        SeedBootstrap.runIfNeeded(repo: repo)

        let top = try XCTUnwrap(repo.item(id: "user:top_gray_tshirt"))
        XCTAssertTrue(repo.delete(top))

        let reopened = ItemRepository(libraryRoot: root)
        XCTAssertNil(reopened.item(id: "user:top_gray_tshirt"), "删掉的示例素材不能自己回来")
        XCTAssertEqual(reopened.allItems().count, 18)
        XCTAssertEqual(SeedBootstrap.runIfNeeded(repo: reopened), 0, "已播种过就不再补")
    }

    func testReimportFillsOnlyTheGaps() throws {
        let root = try temporaryLibrary()
        let repo = ItemRepository(libraryRoot: root)
        SeedBootstrap.runIfNeeded(repo: repo)

        let top = try XCTUnwrap(repo.item(id: "user:top_gray_tshirt"))
        repo.delete(top)
        XCTAssertEqual(SeedBootstrap.reimport(repo: repo), 1, "只补回删掉的那一件")
        XCTAssertNotNil(repo.item(id: "user:top_gray_tshirt"))
        XCTAssertEqual(repo.allItems().count, 19)
    }

    func testRenamedSeedItemKeepsItsId() throws {
        let root = try temporaryLibrary()
        let repo = ItemRepository(libraryRoot: root)
        SeedBootstrap.runIfNeeded(repo: repo)

        let top = try XCTUnwrap(repo.item(id: "user:top_gray_tshirt"))
        let renamed = try XCTUnwrap(repo.rename(top, to: "我的灰短袖"))
        XCTAssertEqual(renamed.name, "我的灰短袖")
        XCTAssertEqual(repo.item(id: "user:top_gray_tshirt")?.name, "我的灰短袖")
    }

    /// 降采样：12MP 级别的原图进库前要压到长边 2048
    func testDownsampleCapsLongEdge() throws {
        let size = CGSize(width: 4000, height: 3000)
        let renderer = UIGraphicsImageRenderer(size: size)
        let big = renderer.image { ctx in
            UIColor.orange.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
        let data = try XCTUnwrap(big.jpegData(compressionQuality: 0.95))

        let small = ImportWizardView.downsampled(data)
        let image = try XCTUnwrap(UIImage(data: small))
        XCTAssertLessThanOrEqual(max(image.size.width, image.size.height), 2048)
        XCTAssertLessThan(small.count, data.count)
    }
}

// MARK: - 录入空槽的方位示例

@MainActor
final class GuideThumbnailTests: XCTestCase {
    func testEveryAngleHasGuideImage() {
        for angle in TryOn2DViewAngle.allCases {
            let image = try? XCTUnwrap(TryOn2DLibrary.guideImage(angle))
            XCTAssertNotNil(image, "缺 \(angle.fileName) 的示例图")
            guard let image else { continue }
            XCTAssertLessThanOrEqual(max(image.size.width, image.size.height), 601, "示例图要压到长边 600")
            XCTAssertGreaterThan(min(image.size.width, image.size.height), 0)
        }
    }

    func testGuideImageHonoursMaxPixel() throws {
        let image = try XCTUnwrap(TryOn2DLibrary.guideImage(.front, maxPixel: 200))
        XCTAssertLessThanOrEqual(max(image.size.width, image.size.height), 201)
    }

    func testGarmentGuideOnlyHasFrontAndBack() throws {
        let front = try XCTUnwrap(TryOn2DLibrary.garmentGuideImage(.front))
        let back = try XCTUnwrap(TryOn2DLibrary.garmentGuideImage(.back))
        XCTAssertNotEqual(front.size, .zero)
        XCTAssertNotEqual(back.size, .zero)
        XCTAssertNil(TryOn2DLibrary.garmentGuideImage(.left), "衣服只要正、背面示例")
    }

    /// 资源没同步 / 目录不存在时要返回 nil，让槽位降级成纯色空槽而不是崩掉
    func testMissingGuideFallsBackToNil() {
        XCTAssertNil(TryOn2DLibrary.image(folder: "no-such-folder-xyz", angle: .front))
    }
}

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
    func testEveryLookHasBundledImage() {
        let looks = OutfitLookLibrary.all()
        XCTAssertFalse(looks.isEmpty, "成片清单为空，成片页会显示空态")
        for look in looks {
            XCTAssertNotNil(
                OutfitLookImages.image(look.image),
                "成片缺图或无法解码：\(look.image)"
            )
            for id in look.garments {
                XCTAssertNotNil(GarmentCatalog.asset(id: id), "成片引用了不存在的单品 \(id)")
            }
        }
    }

    @MainActor
    func testEveryTryOn2DComboIsBundled() {
        let combos = TryOn2DLibrary.allCombos
        XCTAssertEqual(combos.count, 36, "2D 试穿组合数应为 4×3×3=36")
        XCTAssertEqual(TryOn2DLibrary.options(for: .top).count, 4)
        XCTAssertEqual(TryOn2DLibrary.options(for: .bottom).count, 3)
        XCTAssertEqual(TryOn2DLibrary.options(for: .shoes).count, 3)
        for combo in combos {
            XCTAssertNotNil(
                TryOn2DLibrary.image(for: combo),
                "2D 组合缺图或无法解码：\(combo.image)"
            )
            XCTAssertNotNil(GarmentCatalog.asset(id: combo.top), "组合引用了不存在的上衣 \(combo.top)")
            XCTAssertNotNil(GarmentCatalog.asset(id: combo.bottom), "组合引用了不存在的下装 \(combo.bottom)")
            XCTAssertNotNil(GarmentCatalog.asset(id: combo.shoes), "组合引用了不存在的鞋 \(combo.shoes)")
        }
        XCTAssertNotNil(TryOn2DLibrary.combo(top: "top_gray_tshirt", bottom: "bottom_jeans", shoes: "shoes_af1"))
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

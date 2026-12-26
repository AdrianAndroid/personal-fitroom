import XCTest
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
        let newTop = try XCTUnwrap(GarmentCatalog.asset(id: "top_soft_hoodie"))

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
        XCTAssertEqual(GarmentSlot.allCases.count, 7)
        for slot in GarmentSlot.allCases {
            XCTAssertFalse(
                GarmentCatalog.assets(for: slot).isEmpty,
                "类别 \(slot.displayName) 没有内置单品，界面会空白"
            )
        }
    }

    @MainActor
    func testAccessorySlotsDoNotTouchClothingSlots() throws {
        let store = try makeTemporaryStore()
        let model = StudioViewModel(store: store)
        let tee = try XCTUnwrap(GarmentCatalog.asset(id: "top_basic_tee"))
        model.select(tee)
        let before = model.selection(for: .top)

        let bag = try XCTUnwrap(GarmentCatalog.asset(id: "bag_crossbody"))
        model.select(bag)
        XCTAssertEqual(model.selection(for: .bag)?.assetID, bag.id)
        XCTAssertEqual(model.selection(for: .top), before)

        let cap = try XCTUnwrap(GarmentCatalog.asset(id: "headwear_cap"))
        model.select(cap)
        XCTAssertEqual(model.selection(for: .headwear)?.assetID, cap.id)
        XCTAssertEqual(model.selection(for: .top), before)
        XCTAssertNotNil(model.selection(for: .bag))

        model.remove(.bag)
        XCTAssertNil(model.selection(for: .bag))
        XCTAssertEqual(model.selection(for: .headwear)?.assetID, cap.id)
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
        let top = try XCTUnwrap(GarmentCatalog.asset(id: "top_soft_hoodie"))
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

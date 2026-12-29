import Foundation

struct CameraState: Codable, Equatable {
    var yaw: Double = 0
    var pitch: Double = 0.08
    var distance: Double = 2.5

    static let `default` = CameraState()

    mutating func orbit(deltaX: Double, deltaY: Double) {
        yaw -= deltaX * 0.008
        pitch = min(0.65, max(-0.12, pitch + deltaY * 0.005))
    }

    mutating func zoom(scale: Double) {
        guard scale.isFinite, scale > 0 else { return }
        distance = min(4.8, max(1.75, distance / scale))
    }
}

struct Outfit: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var profile: AvatarProfile
    var selections: [GarmentSlot: GarmentSelection]
    var camera: CameraState
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        profile: AvatarProfile,
        selections: [GarmentSlot: GarmentSelection],
        camera: CameraState,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.profile = profile
        self.selections = selections
        self.camera = camera
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        profile = try container.decode(AvatarProfile.self, forKey: .profile)
        selections = try SlotSelectionsCoding.decode(container, .selections)
        camera = try container.decode(CameraState.self, forKey: .camera)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }
}

/// 槽位字典的兼容解码：同为 `[GarmentSlot: GarmentSelection]`，
/// Swift 在不同路径上会编成「对象」或「键值数组」两种形态，老快照必须两种都认。
enum SlotSelectionsCoding {
    static func decode<K: CodingKey>(
        _ container: KeyedDecodingContainer<K>,
        _ key: K
    ) throws -> [GarmentSlot: GarmentSelection] {
        if let object = try? container.decode([String: GarmentSelection].self, forKey: key) {
            var result: [GarmentSlot: GarmentSelection] = [:]
            for (raw, selection) in object {
                if let slot = GarmentSlot(rawValue: raw) { result[slot] = selection }
            }
            return result
        }
        return try container.decode([GarmentSlot: GarmentSelection].self, forKey: key)
    }
}

struct StudioDraft: Codable, Equatable {
    var profile: AvatarProfile
    var selections: [GarmentSlot: GarmentSelection]
    var camera: CameraState
    var currentOutfitID: UUID?

    init(
        profile: AvatarProfile,
        selections: [GarmentSlot: GarmentSelection],
        camera: CameraState,
        currentOutfitID: UUID?
    ) {
        self.profile = profile
        self.selections = selections
        self.camera = camera
        self.currentOutfitID = currentOutfitID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        profile = try container.decode(AvatarProfile.self, forKey: .profile)
        selections = try SlotSelectionsCoding.decode(container, .selections)
        camera = try container.decode(CameraState.self, forKey: .camera)
        currentOutfitID = try container.decodeIfPresent(UUID.self, forKey: .currentOutfitID)
    }

    static let `default` = StudioDraft(
        profile: .default,
        selections: GarmentCatalog.defaultSelections,
        camera: .default,
        currentOutfitID: nil
    )
}

struct LocalSnapshot: Codable, Equatable {
    static let supportedSchemaVersion = 2

    var schemaVersion: Int
    var draft: StudioDraft
    var outfits: [Outfit]
    /// 成品记录：一套组合一条，图在 `Results/<记录 id>/`。
    /// 老文件没有这一段时回落空数组，所以不占 schemaVersion。
    var results: [SavedResult]
    /// 旧版 `Caches/tryon-v2/` 是否已迁进成品层（只跑一次）
    var legacyMigrated: Bool
    /// 本机偏好。老文件没有这一段时回落默认值，所以不占 schemaVersion。
    var settings: AppSettings

    init(
        draft: StudioDraft,
        outfits: [Outfit],
        results: [SavedResult] = [],
        legacyMigrated: Bool = false,
        settings: AppSettings = .default
    ) {
        schemaVersion = Self.supportedSchemaVersion
        self.draft = draft
        self.outfits = outfits
        self.results = results
        self.legacyMigrated = legacyMigrated
        self.settings = settings
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        // v1 只有 draft + outfits，读进来按「没有成片」迁移到 v2
        guard schemaVersion == 1 || schemaVersion == Self.supportedSchemaVersion else {
            throw LocalStoreError.unsupportedSchema(schemaVersion)
        }
        draft = try container.decode(StudioDraft.self, forKey: .draft)
        outfits = try container.decode([Outfit].self, forKey: .outfits)
        // 成品段读不动就当没有（更早版本的成品结构已不兼容）：宁可不显示旧成品，
        // 也不能让一份坏段把整份本地快照读失败、弹「本地数据无法读取」
        results = (try? container.decodeIfPresent([SavedResult].self, forKey: .results)) ?? []
        legacyMigrated = try container.decodeIfPresent(Bool.self, forKey: .legacyMigrated) ?? false
        // 成片层已撤掉：老文件里若还有 shots 段，解码时直接忽略
        settings = try container.decodeIfPresent(AppSettings.self, forKey: .settings) ?? .default
    }
}

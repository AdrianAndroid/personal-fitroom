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
}

struct StudioDraft: Codable, Equatable {
    var profile: AvatarProfile
    var selections: [GarmentSlot: GarmentSelection]
    var camera: CameraState
    var currentOutfitID: UUID?

    static let `default` = StudioDraft(
        profile: .default,
        selections: GarmentCatalog.defaultSelections,
        camera: .default,
        currentOutfitID: nil
    )
}

struct LocalSnapshot: Codable, Equatable {
    static let supportedSchemaVersion = 1

    var schemaVersion: Int
    var draft: StudioDraft
    var outfits: [Outfit]

    init(draft: StudioDraft, outfits: [Outfit]) {
        schemaVersion = Self.supportedSchemaVersion
        self.draft = draft
        self.outfits = outfits
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        guard schemaVersion == Self.supportedSchemaVersion else {
            throw LocalStoreError.unsupportedSchema(schemaVersion)
        }
        draft = try container.decode(StudioDraft.self, forKey: .draft)
        outfits = try container.decode([Outfit].self, forKey: .outfits)
    }
}

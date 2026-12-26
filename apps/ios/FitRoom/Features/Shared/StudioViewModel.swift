import Foundation
import Observation

@MainActor
@Observable
final class StudioViewModel {
    enum SaveState: Equatable {
        case idle
        case saving
        case saved
        case failed(String)

        var title: String {
            switch self {
            case .idle: "仅保存在本机"
            case .saving: "正在保存…"
            case .saved: "已保存到本机"
            case .failed: "保存失败，将重试"
            }
        }
    }

    var profile: AvatarProfile
    var selections: [GarmentSlot: GarmentSelection]
    var camera: CameraState
    var outfits: [Outfit]
    var currentOutfitID: UUID?
    private(set) var saveState: SaveState = .idle
    var storageWarning: String?

    @ObservationIgnored private let store: FitRoomPersisting
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(store: FitRoomPersisting? = nil) {
        let actualStore = store ?? Self.makeDefaultStore()
        self.store = actualStore

        do {
            if let snapshot = try actualStore.load() {
                profile = snapshot.draft.profile
                selections = snapshot.draft.selections
                camera = snapshot.draft.camera
                currentOutfitID = snapshot.draft.currentOutfitID
                outfits = snapshot.outfits
            } else {
                profile = .default
                selections = GarmentCatalog.defaultSelections
                camera = .default
                currentOutfitID = nil
                outfits = []
            }
        } catch {
            profile = .default
            selections = GarmentCatalog.defaultSelections
            camera = .default
            currentOutfitID = nil
            outfits = []
            storageWarning = error.localizedDescription
        }
    }

    var currentOutfitName: String? {
        guard let currentOutfitID else { return nil }
        return outfits.first { $0.id == currentOutfitID }?.name
    }

    private static func makeDefaultStore() -> FitRoomPersisting {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-fitroom.ui-tests") else {
            return JSONLocalStore()
        }

        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FitRoomUITests", isDirectory: true)
        let store = JSONLocalStore(directory: base)
        if arguments.contains("-fitroom.reset") {
            try? FileManager.default.removeItem(at: store.fileURL)
        }
        return store
    }

    var sortedOutfits: [Outfit] {
        outfits.sorted { $0.updatedAt > $1.updatedAt }
    }

    func selection(for slot: GarmentSlot) -> GarmentSelection? {
        selections[slot]
    }

    func asset(for slot: GarmentSlot) -> GarmentAsset? {
        guard let id = selections[slot]?.assetID else { return nil }
        return GarmentCatalog.asset(id: id)
    }

    func color(for slot: GarmentSlot) -> GarmentColor {
        guard let colorID = selections[slot]?.colorID else {
            return GarmentColor.find(GarmentCatalog.asset(id: selections[slot]?.assetID ?? "")?.defaultColorID ?? "")
        }
        return .find(colorID)
    }

    func select(_ asset: GarmentAsset) {
        selections[asset.slot] = asset.selection
        scheduleSave()
    }

    func setColor(_ color: GarmentColor, for slot: GarmentSlot) {
        guard var selection = selections[slot],
              GarmentCatalog.asset(id: selection.assetID) != nil else { return }
        selection.colorID = color.id
        selections[slot] = selection
        scheduleSave()
    }

    func remove(_ slot: GarmentSlot) {
        selections[slot] = nil
        scheduleSave()
    }

    func saveProfile(_ newProfile: AvatarProfile) throws {
        let validated = try newProfile.validated()
        profile = validated
        scheduleSave()
    }

    func resetCamera() {
        camera = .default
        scheduleSave()
    }

    func finishCameraInteraction() {
        scheduleSave()
    }

    @discardableResult
    func saveCurrentOutfit(name requestedName: String) -> UUID {
        let trimmed = requestedName.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackName = currentOutfitName ?? "未命名搭配"
        let finalName = trimmed.isEmpty ? fallbackName : trimmed
        let now = Date()

        if let currentOutfitID,
           let index = outfits.firstIndex(where: { $0.id == currentOutfitID }) {
            outfits[index].name = finalName
            outfits[index].profile = profile
            outfits[index].selections = selections
            outfits[index].camera = camera
            outfits[index].updatedAt = now
        } else {
            let outfit = Outfit(
                name: finalName,
                profile: profile,
                selections: selections,
                camera: camera,
                updatedAt: now
            )
            currentOutfitID = outfit.id
            outfits.append(outfit)
        }
        persistNow()
        return currentOutfitID!
    }

    func open(_ outfit: Outfit) {
        profile = outfit.profile
        selections = outfit.selections
        camera = outfit.camera
        currentOutfitID = outfit.id
        persistNow()
    }

    func rename(_ outfit: Outfit, to requestedName: String) {
        let name = requestedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let index = outfits.firstIndex(where: { $0.id == outfit.id }) else { return }
        if !name.isEmpty {
            outfits[index].name = name
        }
        outfits[index].updatedAt = Date()
        persistNow()
    }

    func delete(_ outfit: Outfit) {
        outfits.removeAll { $0.id == outfit.id }
        if currentOutfitID == outfit.id {
            currentOutfitID = nil
        }
        persistNow()
    }

    func startNewLook() {
        currentOutfitID = nil
        scheduleSave()
    }

    func flush() {
        saveTask?.cancel()
        saveTask = nil
        persistNow()
    }

    func scheduleSave() {
        saveState = .saving
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            self?.persistNow()
        }
    }

    private func persistNow() {
        if let currentOutfitID,
           let index = outfits.firstIndex(where: { $0.id == currentOutfitID }) {
            outfits[index].profile = profile
            outfits[index].selections = selections
            outfits[index].camera = camera
            outfits[index].updatedAt = Date()
        }

        let draft = StudioDraft(
            profile: profile,
            selections: selections,
            camera: camera,
            currentOutfitID: currentOutfitID
        )
        let snapshot = LocalSnapshot(draft: draft, outfits: outfits)

        do {
            try store.save(snapshot)
            saveState = .saved
        } catch {
            saveState = .failed(error.localizedDescription)
        }
    }
}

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
    /// 服务返回后持久保存的成品，按更新时间倒序在「成品」Tab 展示
    var results: [SavedResult]
    var settings: AppSettings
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
                results = snapshot.results
                settings = snapshot.settings
            } else {
                profile = .default
                selections = GarmentCatalog.defaultSelections
                camera = .default
                currentOutfitID = nil
                outfits = []
                results = []
                settings = .default
            }
        } catch {
            profile = .default
            selections = GarmentCatalog.defaultSelections
            camera = .default
            currentOutfitID = nil
            outfits = []
            results = []
            settings = .default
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

    var sortedResults: [SavedResult] {
        results.sorted { $0.updatedAt > $1.updatedAt }
    }

    // MARK: - 成品（服务返回后持久保存）

    /// 把一次成功的出图存成持久成品：先复制 8 方位图进 Application Support，再落元数据
    @discardableResult
    func addResult(
        title: String,
        avatarID: String,
        garmentIDs: [String],
        from signature: String
    ) -> UUID? {
        let result = SavedResult(title: title, avatarID: avatarID, garmentIDs: garmentIDs)
        guard TryOn2DCache.copyCacheToResult(signature: signature, id: result.id) > 0 else {
            return nil
        }
        results.append(result)
        persistNow()
        return result.id
    }

    /// 强制更新成功后只刷新时间戳，id 与历史位置保持稳定
    func touchResult(_ id: UUID) {
        guard let index = results.firstIndex(where: { $0.id == id }) else { return }
        results[index].updatedAt = .now
        persistNow()
    }

    func deleteResult(_ id: UUID) {
        results.removeAll { $0.id == id }
        TryOn2DCache.deleteResult(id)
        persistNow()
    }


    /// 当前选中的单品拼成的默认名字：「灰短袖 · 牛仔裤 · 白 AF1」，没有就「未命名搭配」
    var currentSelectionSummary: String {
        let order: [GarmentSlot] = [.top, .outerwear, .bottom, .shoes, .bag, .eyewear]
        let names = order.compactMap { slot -> String? in
            guard let id = selections[slot]?.assetID else { return nil }
            return GarmentCatalog.asset(id: id)?.name
        }
        return names.isEmpty ? "未命名搭配" : names.joined(separator: " · ")
    }

    /// 把当前搭配另存为一条新记录（已存在当前搭配时另开一条，不覆盖）
    @discardableResult
    func saveSelectionAsOutfit(name: String? = nil) -> UUID {
        let finalName = (name?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? currentSelectionSummary
        let outfit = Outfit(
            name: finalName,
            profile: profile,
            selections: selections,
            camera: camera
        )
        currentOutfitID = outfit.id
        outfits.append(outfit)
        persistNow()
        return outfit.id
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

    // MARK: - 设置

    /// 设置项的写入统一走这里。设置改得很少，直接落盘，不走 500ms 的节流：
    /// 用户改完立刻杀进程也不该丢
    func setOnlyCompatibleByDefault(_ value: Bool) {
        guard settings.onlyCompatibleByDefault != value else { return }
        settings.onlyCompatibleByDefault = value
        persistNow()
    }

    func setShowStandInHints(_ value: Bool) {
        guard settings.showStandInHints != value else { return }
        settings.showStandInHints = value
        persistNow()
    }

    /// 当前人像（内置测试人偶或我自己导入的）
    var selectedAvatar: WardrobeItem? {
        ItemRepository.shared.item(id: settings.avatarIDRaw) ?? ItemRepository.shared.avatars().first
    }

    func setAvatar(_ item: WardrobeItem) {
        guard settings.avatarIDRaw != item.id else { return }
        settings.avatarIDRaw = item.id
        persistNow()
    }

    /// 试穿服务地址（空串 = 没配）
    func setServiceBaseURL(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard settings.serviceBaseURLRaw != trimmed else { return }
        settings.serviceBaseURLRaw = trimmed
        persistNow()
    }

    func setDefaultAngle(_ angle: TryOn2DViewAngle) {
        guard settings.defaultAngleRaw != angle.fileName else { return }
        settings.defaultAngleRaw = angle.fileName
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
        let snapshot = LocalSnapshot(draft: draft, outfits: outfits, results: results, settings: settings)

        do {
            try store.save(snapshot)
            saveState = .saved
        } catch {
            saveState = .failed(error.localizedDescription)
        }
    }
}

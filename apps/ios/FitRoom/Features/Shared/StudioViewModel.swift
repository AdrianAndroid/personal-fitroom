import Foundation
import Observation
import UIKit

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
    var settings: AppSettings
    var currentOutfitID: UUID?
    private(set) var saveState: SaveState = .idle
    var storageWarning: String?
    /// 成品记录：一套组合一条；图在 `Results/<记录 id>/`
    private(set) var results: [SavedResult] = []
    /// 旧版 `Caches/tryon-v2/` 是否已迁进成品层
    private(set) var legacyMigrated = false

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
                legacyMigrated = snapshot.legacyMigrated
                settings = snapshot.settings
            } else {
                profile = .default
                selections = GarmentCatalog.defaultSelections
                camera = .default
                currentOutfitID = nil
                outfits = []
                results = []
                legacyMigrated = false
                settings = .default
            }
        } catch {
            profile = .default
            selections = GarmentCatalog.defaultSelections
            camera = .default
            currentOutfitID = nil
            outfits = []
            results = []
            legacyMigrated = false
            settings = .default
            // 读不回来不再弹窗打扰：JSONLocalStore 已把坏文件备份成 .bak-<时间戳>，这里只记日志
            print("[FitRoom] 本地数据读取失败，已按空库启动：\(error)")
        }
        migrateLegacyIfNeeded()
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
            // 成品图目录一起清：清完记录就没了，留着图只会变成孤儿。
            // 这里**必须**用 base 派生的测试目录，不能用 ResultStore.root——
            // 后者取决于进程参数，一旦判定为正式模式就会把用户真机上的成品图删光
            // （12-30 实测过：主库 Results 被清空，20 条记录只剩空壳）。
            try? FileManager.default.removeItem(at: base.appendingPathComponent("Results", isDirectory: true))
        }
        return store
    }

    var sortedOutfits: [Outfit] {
        outfits.sorted { $0.updatedAt > $1.updatedAt }
    }

    // MARK: - 成品（一套组合一条记录）

    /// 列表顺序：真正生成/重新生成的时间倒序；命中只读不改时间，所以翻看不会打乱顺序
    var sortedResults: [SavedResult] {
        results.sorted { $0.updatedAt > $1.updatedAt }
    }

    /// 按签名找**可命中**的记录：旧版迁入的只读条目不参与命中
    func result(matchingSignature signature: String) -> SavedResult? {
        results.first { !$0.isLegacy && $0.signature == signature }
    }

    func result(id: UUID) -> SavedResult? {
        results.first { $0.id == id }
    }

    var resultsBytes: Int64 {
        ResultStore.totalBytes(of: results.map(\.id))
    }

    var resultsOrphans: [URL] {
        ResultStore.orphans(knownIDs: Set(results.map(\.id)))
    }

    /// 生成成功落成品：同签名已有记录就**覆盖它**，否则新建一条。
    /// 图先写 `Results/<id>.tmp` 再整体替换，写一半失败时旧图原样保留。
    @discardableResult
    func saveResult(
        signature: String,
        title: String,
        avatarID: String?,
        garments: [String: String],
        images: [TryOn2DViewAngle: UIImage],
        now: Date = .now
    ) throws -> SavedResult {
        var payload: [TryOn2DViewAngle: Data] = [:]
        for (angle, image) in images {
            if let data = image.jpegData(compressionQuality: 0.92) { payload[angle] = data }
        }
        guard payload[.front] != nil else {
            throw ResultStoreError.noFrontImage
        }

        if let index = results.firstIndex(where: { !$0.isLegacy && $0.signature == signature }) {
            let id = results[index].id
            try ResultStore.replace(images: payload, id: id)
            results[index].updatedAt = now
            results[index].title = title
            results[index].avatarID = avatarID
            results[index].garments = garments
            persistNow()
            return results[index]
        }

        let record = SavedResult(
            title: title,
            createdAt: now,
            updatedAt: now,
            avatarID: avatarID,
            garments: garments,
            signature: signature
        )
        do {
            try ResultStore.write(images: payload, id: record.id)
        } catch {
            ResultStore.delete(id: record.id)
            throw error
        }
        results.append(record)
        persistNow()
        return record
    }

    /// 批量删：逐条尽力而为，单条失败不中断，返回「删了几条 / 几条失败」
    @discardableResult
    func deleteResults(ids: [UUID]) -> (deleted: Int, failed: Int) {
        var deleted = 0
        var failed = 0
        for id in ids {
            ResultStore.delete(id: id)
            if FileManager.default.fileExists(atPath: ResultStore.directory(for: id).path) {
                failed += 1
            } else {
                results.removeAll { $0.id == id }
                deleted += 1
            }
        }
        if deleted > 0 { persistNow() }
        return (deleted, failed)
    }

    /// 只清没有记录引用的目录，返回释放的字节数
    @discardableResult
    func cleanupOrphans() -> Int64 {
        let freed = ResultStore.deleteOrphans(knownIDs: Set(results.map(\.id)))
        return freed
    }

    /// 回试穿继续改：把记录里当时的人像与各槽单品回填到当前草稿（不发请求）
    func apply(result: SavedResult) {
        guard !result.isLegacy else { return }
        if let avatarID = result.avatarID, !avatarID.isEmpty {
            settings.avatarIDRaw = avatarID
        }
        var next: [GarmentSlot: GarmentSelection] = [:]
        for slot in GarmentSlot.allCases {
            guard let raw = result.garments[slot.rawValue], !raw.isEmpty else { continue }
            let colorID = selections[slot]?.colorID ?? GarmentColor.all[0].id
            next[slot] = GarmentSelection(assetID: raw, colorID: colorID)
        }
        selections = next
        currentOutfitID = nil
        persistNow()
    }

    /// 这条记录引用的素材里，已经不在衣橱的有几个（人像 + 各槽）
    func missingAssetCount(of result: SavedResult) -> Int {
        var missing = 0
        if let avatarID = result.avatarID, !avatarID.isEmpty,
           ItemRepository.shared.item(legacyID: avatarID) == nil {
            missing += 1
        }
        for raw in result.garments.values where ItemRepository.shared.item(legacyID: raw) == nil {
            missing += 1
        }
        return missing
    }

    #if DEBUG
    /// 测试用：直接塞记录（不落盘、不动文件），用来验证命中与旧版条目规则
    func replaceResultsForTesting(_ new: [SavedResult]) {
        results = new
    }
    #endif

    /// 旧版 `Caches/tryon-v2/` 迁成只读历史成品：只跑一次，后台做文件搬运，不阻断启动
    func migrateLegacyIfNeeded() {
        guard !legacyMigrated else { return }
        legacyMigrated = true
        persistNow()

        let knownSignatures = Set(results.map(\.signature))
        Task.detached(priority: .utility) {
            let sets = ResultStore.legacySets()
            guard !sets.isEmpty else { return }
            var created: [SavedResult] = []
            for set in sets {
                if knownSignatures.contains(set.signature) {
                    // 已有同签名记录：删掉旧目录，不产生重复条目
                    ResultStore.removeLegacyDirectory(set.directory)
                    continue
                }
                let record = SavedResult(
                    title: "历史成品 · \(Self.legacyTitleFormatter.string(from: set.createdAt))",
                    createdAt: set.createdAt,
                    updatedAt: set.createdAt,
                    avatarID: nil,
                    garments: [:],
                    signature: set.signature,
                    isLegacy: true
                )
                do {
                    try ResultStore.write(images: set.images, id: record.id)
                    created.append(record)
                    ResultStore.removeLegacyDirectory(set.directory)
                } catch {
                    ResultStore.delete(id: record.id)
                    print("[FitRoom] 旧成品迁移失败 \(set.signature)：\(error)")
                }
            }
            guard !created.isEmpty else { return }
            await MainActor.run {
                self.results.append(contentsOf: created)
                self.persistNow()
            }
        }
    }

    private static let legacyTitleFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter
    }()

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
        let snapshot = LocalSnapshot(
            draft: draft,
            outfits: outfits,
            results: results,
            legacyMigrated: legacyMigrated,
            settings: settings
        )

        do {
            try store.save(snapshot)
            saveState = .saved
        } catch {
            saveState = .failed(error.localizedDescription)
        }
    }
}

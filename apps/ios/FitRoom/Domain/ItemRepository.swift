import Foundation

/// 一个资源来源。包内示例素材（`Seed`）与我的库（`Library/`）都实现这套接口，
/// 上层不区分「内置」还是「我的」，可写性不同而已。
protocol ItemSource {
    var isWritable: Bool { get }
    func items() -> [WardrobeItem]
    func url(for item: WardrobeItem, relativePath: String) -> URL?
}

/// 包内示例素材源。条目从 `seed-items.json` 读，图指向包内资源。
/// 它只在「还没把示例素材物化进我的库」时参与查询，正常使用后不再被读到。
struct SeedItemSource: ItemSource {
    let root: URL?
    let stored: [WardrobeItem]

    var isWritable: Bool { false }

    init(root: URL?, items: [WardrobeItem]) {
        self.root = root
        self.stored = items
    }

    func items() -> [WardrobeItem] { stored }

    func url(for item: WardrobeItem, relativePath: String) -> URL? {
        root?.appendingPathComponent(relativePath)
    }
}

/// 我的库：`Application Support/Library/{items,avatars}/<id 去掉前缀>/item.json`
struct LibraryItemSource: ItemSource {
    let root: URL

    var isWritable: Bool { true }

    init(root: URL) {
        self.root = root
    }

    private var searchDirectories: [URL] {
        ["items", "avatars"].map { root.appendingPathComponent($0) }
    }

    func items() -> [WardrobeItem] {
        let fm = FileManager.default
        var result: [WardrobeItem] = []
        for dir in searchDirectories {
            guard let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
            for entry in entries {
                let json = entry.appendingPathComponent("item.json")
                guard let data = try? Data(contentsOf: json),
                      let item = try? JSONDecoder.fitRoom.decode(WardrobeItem.self, from: data) else { continue }
                result.append(item)
            }
        }
        return result.sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
    }

    func url(for item: WardrobeItem, relativePath: String) -> URL? {
        guard item.source == .user else { return nil }
        let folder = Self.folderName(for: item)
        return folderURL(for: item).appendingPathComponent(relativePath)
    }

    func folderURL(for item: WardrobeItem) -> URL {
        root.appendingPathComponent(Self.folderBase(for: item))
            .appendingPathComponent(Self.folderName(for: item))
    }

    /// 按类型决定目录：人像 / 普通单品
    static func folderBase(for item: WardrobeItem) -> String {
        item.isAvatar ? "avatars" : "items"
    }

    /// 目录名用 id 去掉 `user:` 前缀
    static func folderName(for item: WardrobeItem) -> String {
        item.id.hasPrefix("user:") ? String(item.id.dropFirst(5)) : item.id
    }
}

/// 统一仓库：我的库是唯一真源，包内示例素材只用来做首启播种。
///
/// 规矩：
/// - 首次启动把示例素材物化进 `Library/`（见 `SeedBootstrap`），之后与用户录入完全同构；
/// - 播种完成后不再读种子，所以删掉的示例素材不会自己回来；
/// - 删掉整个 `Library/` 等于回到「刚装好」的状态，下次启动会重新播种。
final class ItemRepository {
    struct Stats: Equatable {
        var garments: Int
        var avatars: Int
        var seeded: Bool

        var total: Int { garments + avatars }
    }

    static let shared = ItemRepository()

    let seed: SeedItemSource
    let library: LibraryItemSource

    init(bundle: Bundle = .main, libraryRoot: URL? = nil) {
        let root = libraryRoot ?? Self.defaultLibraryRoot()
        seed = SeedItemSource(
            root: bundle.resourceURL,
            items: Self.loadSeedItems(bundle: bundle)
        )
        library = LibraryItemSource(root: root)
    }

    var libraryRoot: URL { library.root }

    /// 示例素材是否已经物化进我的库
    var isSeeded: Bool {
        FileManager.default.fileExists(atPath: library.root.appendingPathComponent(SeedBootstrap.markerName).path)
    }

    // MARK: - 查询

    func allItems() -> [WardrobeItem] {
        let mine = library.items()
        // 还没播种时把种子接上，避免首帧空列表；播种后种子彻底退出
        return isSeeded ? mine : (mine + seed.items())
    }

    func items(slot: GarmentSlot) -> [WardrobeItem] {
        allItems().filter { $0.slot == slot }
    }

    func avatars() -> [WardrobeItem] {
        allItems().filter { $0.isAvatar }
    }

    func item(id: String) -> WardrobeItem? {
        let normalized = WardrobeItem.normalizedID(id)
        return allItems().first { $0.id == normalized }
    }

    func source(of item: WardrobeItem) -> ItemSource {
        item.source == .user ? library : seed
    }

    var stats: Stats {
        let all = library.items()
        return Stats(
            garments: all.filter { !$0.isAvatar }.count,
            avatars: all.filter { $0.isAvatar }.count,
            seeded: isSeeded
        )
    }

    // MARK: - 取图

    /// 取某个方位的图；缺方位时退到最接近的已有方位，并告诉调用方实际用的是哪一面
    func imageURL(for item: WardrobeItem, angle: TryOn2DViewAngle) -> (url: URL, angle: TryOn2DViewAngle)? {
        guard let closest = item.closestView(to: angle) else { return nil }
        guard let url = source(of: item).url(for: item, relativePath: closest.view.path) else { return nil }
        return (url, closest.angle)
    }

    func imageURL(for item: WardrobeItem, relativePath: String) -> URL? {
        source(of: item).url(for: item, relativePath: relativePath)
    }

    // MARK: - 写

    /// 删除一件单品或一个人像。只删 `Library/` 里的目录，`items` 与示例素材无关。
    @discardableResult
    func delete(_ item: WardrobeItem) -> Bool {
        guard item.source == .user else { return false }
        let fm = FileManager.default
        let dir = library.folderURL(for: item)
        guard (try? fm.removeItem(at: dir)) != nil else { return false }
        return true
    }

    /// 改名：写回 item.json，图片与方位不动
    @discardableResult
    func rename(_ item: WardrobeItem, to newName: String) -> WardrobeItem? {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard item.source == .user, !trimmed.isEmpty else { return nil }
        var updated = item
        updated.name = trimmed
        let dir = library.folderURL(for: item)
        let json = dir.appendingPathComponent("item.json")
        guard let data = try? JSONEncoder.fitRoom.encode(updated),
              (try? data.write(to: json, options: .atomic)) != nil else { return nil }
        return updated
    }

    // MARK: - 旧 UI 桥

    /// 给现有 UI 用的单品视图。id 去掉前缀，保证旧快照与 `combos.json` 的短代号仍对得上。
    var garments: [GarmentAsset] {
        allItems().compactMap { item -> GarmentAsset? in
            guard item.kind == .garment || item.kind == .accessory, let slot = item.slot else { return nil }
            return GarmentAsset(
                id: Self.legacyID(item.id),
                name: item.name,
                detail: item.detail,
                slot: slot,
                style: item.style ?? .basicTee,
                textureID: item.textureID ?? "",
                defaultColorID: item.colorID ?? "paper"
            )
        }
    }

    /// 去掉 `seed:` / `user:` 前缀，只留短代号（`user:top_gray_tshirt` → `top_gray_tshirt`）
    static func legacyID(_ id: String) -> String {
        guard let colon = id.firstIndex(of: ":") else { return id }
        return String(id[id.index(after: colon)...])
    }

    // MARK: - 内部

    private static func defaultLibraryRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Library", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func loadSeedItems(bundle: Bundle) -> [WardrobeItem] {
        guard let url = bundle.url(forResource: "seed-items", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            print("[FitRoom] 缺少 seed-items.json，衣橱只剩硬编码兜底")
            return []
        }
        struct Payload: Codable {
            var schemaVersion: Int
            var items: [WardrobeItem]
        }
        do {
            return try JSONDecoder.fitRoom.decode(Payload.self, from: data).items
        } catch {
            print("[FitRoom] seed-items.json 解析失败：\(error)")
            return []
        }
    }
}

/// 示例素材播种：把包里的示例素材「当作用户导入」写进我的库。
///
/// 这是新用户第一次打开 App 时被代填的一次录入——此后它们就是普通条目：
/// 能改名、能删、能补方位；删了不会自己回来。想恢复就点设置里的「重新导入示例素材」。
enum SeedBootstrap {
    static let markerName = ".seeded"

    /// 首次启动跑一次。已经播种过就直接返回。
    @discardableResult
    static func runIfNeeded(repo: ItemRepository = .shared) -> Int {
        guard !repo.isSeeded else { return 0 }
        let count = write(items: repo.seed.items(), repo: repo, skippingExisting: false)
        markSeeded(repo: repo)
        return count
    }

    /// 手动恢复：只补缺，不动用户自己导入的东西，也不覆盖已改过名的示例条目
    @discardableResult
    static func reimport(repo: ItemRepository = .shared) -> Int {
        let count = write(items: repo.seed.items(), repo: repo, skippingExisting: true)
        markSeeded(repo: repo)
        return count
    }

    private static func markSeeded(repo: ItemRepository) {
        let url = repo.libraryRoot.appendingPathComponent(markerName)
        try? Data("1".utf8).write(to: url, options: .atomic)
    }

    private static func write(items: [WardrobeItem], repo: ItemRepository, skippingExisting: Bool) -> Int {
        let fm = FileManager.default
        var written = 0
        for seedItem in items {
            // 用稳定的 id，补缺时才认得出来：「user:top_gray_tshirt」
            let legacy = ItemRepository.legacyID(seedItem.id)
            let id = "user:" + legacy
            var probe = WardrobeItem(id: id, source: .user, kind: seedItem.kind, slot: seedItem.slot, name: seedItem.name)
            let dir = repo.library.folderURL(for: probe)
            let jsonURL = dir.appendingPathComponent("item.json")
            if skippingExisting, fm.fileExists(atPath: jsonURL.path) { continue }

            // 逐方位把包里的图拷一份进库：之后删条目就是真删，不再依赖包内资源
            var copied: [String: ItemView] = [:]
            for (rawAngle, view) in seedItem.views {
                guard let angle = TryOn2DViewAngle(rawValue: rawAngle),
                      repo.seed.url(for: seedItem, relativePath: view.path) != nil else { continue }
                copied[angle.fileName] = ItemView(path: "views/\(angle.fileName).jpg", crop: view.crop)
            }
            guard !copied.isEmpty else { continue }

            probe.views = copied
            probe.detail = seedItem.detail
            probe.style = seedItem.style
            probe.colorID = seedItem.colorID
            probe.textureID = seedItem.textureID
            probe.createdAt = seedItem.createdAt ?? Date()

            do {
                try fm.createDirectory(at: dir.appendingPathComponent("views"), withIntermediateDirectories: true)
                for (rawAngle, view) in seedItem.views {
                    guard let angle = TryOn2DViewAngle(rawValue: rawAngle),
                          let source = repo.seed.url(for: seedItem, relativePath: view.path) else { continue }
                    let target = dir.appendingPathComponent("views/\(angle.fileName).jpg")
                    if !fm.fileExists(atPath: target.path) {
                        try fm.copyItem(at: source, to: target)
                    }
                }
                try JSONEncoder.fitRoom.encode(probe).write(to: jsonURL, options: .atomic)
                written += 1
            } catch {
                print("[FitRoom] 示例素材播种失败 \(probe.name)：\(error)")
            }
        }
        return written
    }
}

extension JSONDecoder {
    /// 仓库统一的时间解码（ISO8601，带与不带宽毫秒都吃）
    static var fitRoom: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

extension JSONEncoder {
    /// 仓库统一的时间编码，与 `JSONDecoder.fitRoom` 对称
    static var fitRoom: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

extension Notification.Name {
    /// 我的库被改动（重导示例、外部写入），衣橱等页面据此重算
    static let fitRoomLibraryChanged = Notification.Name("fitRoom.libraryChanged")
}

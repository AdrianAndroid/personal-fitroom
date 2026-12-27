import Foundation

/// 一个资源来源。内置（`Bundle/Seed`）与用户库（`Library/`）都实现这套接口，
/// 上层不区分「内置」还是「我的」，只有可写性不同。
protocol ItemSource {
    var isWritable: Bool { get }
    func items() -> [WardrobeItem]
    func url(for item: WardrobeItem, relativePath: String) -> URL?
}

/// 包内只读种子。条目从 `seed-items.json` 读，图直接指向包内资源。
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

/// 用户库：`Application Support/Library/{items,avatars}/<id 去掉前缀>/item.json`
struct LibraryItemSource: ItemSource {
    let root: URL

    var isWritable: Bool { true }

    init(root: URL) {
        self.root = root
    }

    private var searchDirectories: [URL] {
        ["items", "avatars", "looks"].map { root.appendingPathComponent($0) }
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
        let base = Self.folderBase(for: item)
        return root.appendingPathComponent(base).appendingPathComponent(folder).appendingPathComponent(relativePath)
    }

    /// 按类型决定目录：人像 / 造型 / 普通单品
    static func folderBase(for item: WardrobeItem) -> String {
        switch item.kind {
        case .avatar: "avatars"
        case .look: "looks"
        case .garment, .accessory: "items"
        }
    }

    /// 目录名用 id 去掉 `user:` 前缀
    static func folderName(for item: WardrobeItem) -> String {
        item.id.hasPrefix("user:") ? String(item.id.dropFirst(5)) : item.id
    }
}

/// 统一仓库：内置种子 + 用户库。
///
/// 规矩：
/// - 用户库在上、种子在下，但两者 id 互不相同（`user:` / `seed:` 前缀），不做合并覆盖；
/// - 不做首次启动复制，`Library/` 为空时天然回落到种子；
/// - 删掉 `Library/` 等于回到「纯内置测试版」。
final class ItemRepository {
    struct Stats: Equatable {
        var seedGarments: Int
        var seedAvatars: Int
        var userGarments: Int
        var userAvatars: Int
        var userLooks: Int = 0

        var seedTotal: Int { seedGarments + seedAvatars }
        var userTotal: Int { userGarments + userAvatars + userLooks }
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

    // MARK: - 查询

    func allItems() -> [WardrobeItem] {
        library.items() + seed.items()
    }

    func items(slot: GarmentSlot) -> [WardrobeItem] {
        allItems().filter { $0.slot == slot }
    }

    func avatars() -> [WardrobeItem] {
        allItems().filter { $0.isAvatar }
    }

    func looks() -> [WardrobeItem] {
        allItems().filter { $0.isLook }
    }

    func item(id: String) -> WardrobeItem? {
        let normalized = WardrobeItem.normalizedID(id)
        return allItems().first { $0.id == normalized }
    }

    func source(of item: WardrobeItem) -> ItemSource {
        item.source == .user ? library : seed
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

    // MARK: - 旧 UI 桥

    /// 给现有 UI 用的单品视图。id 去掉 `seed:` 前缀，保证旧快照与 `combos.json` 的短代号仍对得上。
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

    var stats: Stats {
        let all = allItems()
        return Stats(
            seedGarments: all.filter { $0.source == .seed && !$0.isAvatar && !$0.isLook }.count,
            seedAvatars: all.filter { $0.source == .seed && $0.isAvatar }.count,
            userGarments: all.filter { $0.source == .user && !$0.isAvatar && !$0.isLook }.count,
            userAvatars: all.filter { $0.source == .user && $0.isAvatar }.count,
            userLooks: all.filter { $0.source == .user && $0.isLook }.count
        )
    }

    static func legacyID(_ id: String) -> String {
        id.hasPrefix("seed:") ? String(id.dropFirst(5)) : id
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

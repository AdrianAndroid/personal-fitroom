import Foundation
import UIKit

/// 一个资源来源。所有条目都在 `Library/` 里，读写路径一致。
protocol ItemSource {
    var isWritable: Bool { get }
    func items() -> [WardrobeItem]
    func url(for item: WardrobeItem, relativePath: String) -> URL?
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

/// 统一仓库：我的库是唯一真源，包内没有任何素材、也没有内置兜底。
final class ItemRepository {
    struct Stats: Equatable {
        var garments: Int
        var avatars: Int

        var total: Int { garments + avatars }
    }

    static let shared = ItemRepository()

    let library: LibraryItemSource

    init(bundle: Bundle = .main, libraryRoot: URL? = nil) {
        _ = bundle
        library = LibraryItemSource(root: libraryRoot ?? Self.defaultLibraryRoot())
    }

    var libraryRoot: URL { library.root }

    // MARK: - 查询

    func allItems() -> [WardrobeItem] { library.items() }

    func items(slot: GarmentSlot) -> [WardrobeItem] {
        allItems().filter { $0.slot == slot }
    }

    func avatars() -> [WardrobeItem] {
        allItems().filter { $0.isAvatar }
    }

    /// 按 UI 用的短代号（去掉 `user:` 前缀）反查条目
    func item(legacyID: String) -> WardrobeItem? {
        allItems().first { Self.legacyID($0.id) == legacyID || $0.id == legacyID }
    }

    func item(id: String) -> WardrobeItem? {
        let normalized = WardrobeItem.normalizedID(id)
        return allItems().first { $0.id == normalized }
    }

    func source(of item: WardrobeItem) -> ItemSource { library }

    var stats: Stats {
        let all = library.items()
        return Stats(
            garments: all.filter { !$0.isAvatar }.count,
            avatars: all.filter { $0.isAvatar }.count
        )
    }

    // MARK: - 取图（全部来自沙盒里的真实录入）

    /// 取某个方位的图；缺方位时退到最接近的已有方位，并告诉调用方实际用的是哪一面
    func imageURL(for item: WardrobeItem, angle: TryOn2DViewAngle) -> (url: URL, angle: TryOn2DViewAngle)? {
        guard let closest = item.closestView(to: angle) else { return nil }
        guard let url = source(of: item).url(for: item, relativePath: closest.view.path) else { return nil }
        return (url, closest.angle)
    }

    func imageURL(for item: WardrobeItem, relativePath: String) -> URL? {
        source(of: item).url(for: item, relativePath: relativePath)
    }

    /// 单品真实缩略图：正面优先，缺正面退到最近方位；没有录入图就返回 nil，不画假图标
    func thumbnail(for item: WardrobeItem, angle: TryOn2DViewAngle = .front) -> UIImage? {
        guard let hit = imageURL(for: item, angle: angle) else { return nil }
        return UIImage(contentsOfFile: hit.url.path)
    }

    /// 按 UI 短代号取真实缩略图
    func thumbnail(legacyID: String) -> UIImage? {
        guard let item = item(legacyID: legacyID) else { return nil }
        return thumbnail(for: item)
    }

    // MARK: - 写

    /// 删除一件单品或一个人像。只删 `Library/` 里的目录。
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

    /// 去掉 `user:` 前缀，只留短代号（`user:top_gray_tshirt` → `top_gray_tshirt`）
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
    /// 我的库被改动（外部写入），衣橱等页面据此重算
    static let fitRoomLibraryChanged = Notification.Name("fitRoom.libraryChanged")
}

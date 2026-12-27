import Foundation
import UIKit

/// 一次导入的草稿：类型 + 元数据 + 若干张图（每张带一个方位，可为空 = 未使用）
struct ImportDraft {
    var kind: WardrobeKind
    var slot: GarmentSlot?
    var name: String
    var detail: String = ""
    var colorID: String?
    var images: [ImportImage] = []
}

struct ImportImage: Identifiable, Equatable {
    let id = UUID()
    var fileName: String
    var data: Data
    /// 自动/手动分配的方位；nil 表示这张不导入
    var angle: TryOn2DViewAngle?
}

enum ImportError: LocalizedError {
    case noImages
    case missingName
    case missingSlot
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .noImages: "至少选一张图"
        case .missingName: "给这件东西起个名字"
        case .missingSlot: "选一个类别"
        case .writeFailed(let detail): "写入失败：\(detail)"
        }
    }
}

/// 方位自动分配：先看文件名，再按标准顺序补空位。
///
/// 之所以两种都用：素材常常是 `front.jpg / fl45.jpg …`（文件名能猜），
/// 也可能是手机相册里的 `IMG_1234.jpg`（只能按选中顺序补）。
enum AngleAssigner {
    /// 导入时的规范顺序（与罗盘一致，从正面顺时针）
    static let order: [TryOn2DViewAngle] = [
        .front, .frontLeft45, .left, .backLeft45, .back, .backRight45, .right, .frontRight45
    ]

    private static let keywords: [(TryOn2DViewAngle, [String])] = [
        (.frontLeft45, ["frontleft", "fl45", "左前"]),
        (.frontRight45, ["frontright", "fr45", "右前"]),
        (.backLeft45, ["backleft", "bl45", "后左"]),
        (.backRight45, ["backright", "br45", "后右"]),
        (.front, ["front", "正面", "正前", "前"]),
        (.back, ["back", "背面", "正背", "背", "后"]),
        (.left, ["left", "正左", "左侧", "左"]),
        (.right, ["right", "正右", "右侧", "右"])
    ]

    /// 文件名猜方位。最长命中优先（`bl45` 不能被 `back` 抢走）
    static func suggest(fileName: String) -> TryOn2DViewAngle? {
        let lowered = fileName.lowercased()
        var best: (TryOn2DViewAngle, Int)?
        for (angle, words) in keywords {
            for word in words where lowered.contains(word) {
                if best == nil || word.count > best!.1 {
                    best = (angle, word.count)
                }
            }
        }
        return best?.0
    }

    /// 批量分配：文件名命中且方位未被占用的直接用；剩下的按规范顺序补空位
    static func assign(fileNames: [String]) -> [TryOn2DViewAngle?] {
        var result = [TryOn2DViewAngle?](repeating: nil, count: fileNames.count)
        var used = Set<TryOn2DViewAngle>()

        for (index, name) in fileNames.enumerated() {
            if let hit = suggest(fileName: name), !used.contains(hit) {
                result[index] = hit
                used.insert(hit)
            }
        }

        var free = order.filter { !used.contains($0) }
        for index in fileNames.indices where result[index] == nil {
            guard let next = free.first else { break }
            free.removeFirst()
            result[index] = next
        }
        return result
    }
}

/// 把导入草稿落到 `Library/`。与种子走同一份 `item.json` schema，
/// 区别只有目录（`items/` 或 `avatars/`）与 `source: user`。
final class ItemImporter {
    let root: URL

    init(root: URL? = nil) {
        self.root = root ?? Self.defaultRoot()
    }

    @discardableResult
    func save(_ draft: ImportDraft) throws -> WardrobeItem {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw ImportError.missingName }
        if draft.kind == .garment || draft.kind == .accessory, draft.slot == nil { throw ImportError.missingSlot }
        let picked = draft.images.compactMap { image -> (TryOn2DViewAngle, ImportImage)? in
            guard let angle = image.angle else { return nil }
            return (angle, image)
        }
        guard !picked.isEmpty else { throw ImportError.noImages }

        let id = "user:\(UUID().uuidString)"
        let folder = itemFolder(for: id, kind: draft.kind)
        let viewsFolder = folder.appendingPathComponent("views", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: viewsFolder, withIntermediateDirectories: true)
        } catch {
            throw ImportError.writeFailed(error.localizedDescription)
        }

        var views: [String: ItemView] = [:]
        for (angle, image) in picked {
            let relative = "views/\(angle.fileName).jpg"
            let url = folder.appendingPathComponent(relative)
            // 统一转成 JPEG：相册里可能是 HEIC，直接写原数据会让 UIImage 读不出来
            let payload = UIImage(data: image.data)?.jpegData(compressionQuality: 0.9) ?? image.data
            do {
                try payload.write(to: url)
            } catch {
                throw ImportError.writeFailed(error.localizedDescription)
            }
            views[angle.fileName] = ItemView(path: relative)
        }

        let item = WardrobeItem(
            id: id,
            source: .user,
            kind: draft.kind,
            slot: draft.kind == .garment || draft.kind == .accessory ? draft.slot : nil,
            name: name,
            detail: draft.detail,
            style: nil,
            colorID: draft.colorID,
            textureID: nil,
            views: views,
            createdAt: Date()
        )
        do {
            let data = try JSONEncoder.fitRoom.encode(item)
            try data.write(to: folder.appendingPathComponent("item.json"))
        } catch {
            throw ImportError.writeFailed(error.localizedDescription)
        }
        return item
    }

    private func itemFolder(for id: String, kind: WardrobeKind) -> URL {
        let base = root.appendingPathComponent(LibraryItemSource.folderBase(for: WardrobeItem(
            id: id, source: .user, kind: kind, name: ""
        )), isDirectory: true)
        let name = id.hasPrefix("user:") ? String(id.dropFirst(5)) : id
        return base.appendingPathComponent(name, isDirectory: true)
    }

    static func defaultRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Library", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}

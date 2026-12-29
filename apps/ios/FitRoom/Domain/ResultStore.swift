import Foundation
import UIKit

enum ResultStoreError: LocalizedError, Equatable {
    case noFrontImage

    var errorDescription: String? {
        switch self {
        case .noFrontImage: "服务没返回正面图，这次不算一套成品"
        }
    }
}

/// 成品图的落盘：一套记录一个目录 `Application Support/FitRoom/Results/<记录 id>/`，里面 8 张 `<方位>.jpg`。
///
/// 规矩（见 `openspec/changes/results-tab-restore`）：
/// - 图只能来自服务返回，App 不合图、不预置；
/// - 先写 `Results/<id>.tmp/`，8 张都写成功再整体换成 `<id>/`：写一半失败时旧图原样保留；
/// - 删除只删这条记录自己的目录，绝不碰素材库；
/// - 不设容量上限、不自动清理，只有用户主动删与「清理孤儿文件」两种减容方式。
enum ResultStore {
    /// 全部记录图的根目录。
    /// UI 测试模式下换到 `FitRoomUITests/Results`，与正式成品隔离——
    /// 测试出的图不许混进用户真正在看的成品列表。
    static var isUITesting: Bool {
        ProcessInfo.processInfo.arguments.contains("-fitroom.ui-tests")
    }

    static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(isUITesting ? "FitRoomUITests" : "FitRoom", isDirectory: true)
            .appendingPathComponent("Results", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    /// 旧版成品目录（只读来源，迁完即删）
    static var legacyRoot: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("tryon-v2", isDirectory: true)
    }

    static func directory(for id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    private static func temporaryDirectory(for id: UUID) -> URL {
        root.appendingPathComponent("\(id.uuidString).tmp", isDirectory: true)
    }

    // MARK: - 写

    /// 新建：8 张图写进临时目录，全部成功再整体落成正式目录
    @discardableResult
    static func write(images: [TryOn2DViewAngle: Data], id: UUID) throws -> Int {
        try replace(images: images, id: id)
    }

    /// 覆盖（含新建）：先写 `<id>.tmp`，成功后替换 `<id>`
    @discardableResult
    static func replace(images: [TryOn2DViewAngle: Data], id: UUID) throws -> Int {
        let fm = FileManager.default
        let temp = temporaryDirectory(for: id)
        try? fm.removeItem(at: temp)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)

        var written = 0
        do {
            for (angle, data) in images {
                try data.write(to: temp.appendingPathComponent("\(angle.fileName).jpg"), options: .atomic)
                written += 1
            }
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }

        let target = directory(for: id)
        if fm.fileExists(atPath: target.path) {
            try fm.removeItem(at: target)
        }
        try fm.moveItem(at: temp, to: target)
        return written
    }

    // MARK: - 读

    static func imageData(id: UUID, angle: TryOn2DViewAngle) -> Data? {
        let url = directory(for: id).appendingPathComponent("\(angle.fileName).jpg")
        return try? Data(contentsOf: url)
    }

    static func image(id: UUID, angle: TryOn2DViewAngle) -> UIImage? {
        guard let data = imageData(id: id, angle: angle) else { return nil }
        return UIImage(data: data)
    }

    enum Completeness: Equatable {
        case complete
        case partial([TryOn2DViewAngle])
        case missing

        var hasAny: Bool {
            switch self {
            case .complete: true
            case .partial(let angles): !angles.isEmpty
            case .missing: false
            }
        }

        /// 供界面判断「正面有没有」，列表缩略图固定取正面
        var hasFront: Bool {
            switch self {
            case .complete: true
            case .partial(let angles): angles.contains(.front)
            case .missing: false
            }
        }
    }

    static func completeness(of id: UUID) -> Completeness {
        var found: [TryOn2DViewAngle] = []
        for angle in TryOn2DViewAngle.allCases {
            let url = directory(for: id).appendingPathComponent("\(angle.fileName).jpg")
            if FileManager.default.fileExists(atPath: url.path) { found.append(angle) }
        }
        if found.isEmpty { return .missing }
        if found.count == TryOn2DViewAngle.allCases.count { return .complete }
        return .partial(found)
    }

    // MARK: - 删

    static func delete(id: UUID) {
        let fm = FileManager.default
        try? fm.removeItem(at: directory(for: id))
        try? fm.removeItem(at: temporaryDirectory(for: id))
    }

    // MARK: - 占用与孤儿

    static func bytes(of directory: URL) -> Int64 {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for item in items {
            let values = try? item.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
            if values?.isDirectory == true {
                total += bytes(of: item)
            } else if let size = values?.fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    /// 只统计有记录引用的目录（孤儿不计入）
    static func totalBytes(of ids: [UUID]) -> Int64 {
        ids.reduce(Int64(0)) { $0 + bytes(of: directory(for: $1)) }
    }

    /// 没有记录引用的目录（含 `<id>.tmp` 残留）
    static func orphans(knownIDs: Set<UUID>) -> [URL] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return entries.filter { url in
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { return false }
            let name = url.lastPathComponent
            if name.hasSuffix(".tmp") { return true }
            return UUID(uuidString: name).map { !knownIDs.contains($0) } ?? true
        }
    }

    @discardableResult
    static func deleteOrphans(knownIDs: Set<UUID>) -> Int64 {
        let fm = FileManager.default
        var freed: Int64 = 0
        for url in orphans(knownIDs: knownIDs) {
            freed += bytes(of: url)
            try? fm.removeItem(at: url)
        }
        return freed
    }

    // MARK: - 旧版迁移

    struct LegacySet {
        let signature: String
        let directory: URL
        let createdAt: Date
        /// 该目录里能读到的方位图
        let images: [TryOn2DViewAngle: Data]
    }

    /// 旧 `Caches/tryon-v2/<签名>/` 里的套：只认有正面图的目录
    static func legacySets() -> [LegacySet] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: legacyRoot,
            includingPropertiesForKeys: [.creationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return entries.compactMap { dir -> LegacySet? in
            guard (try? dir.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { return nil }
            var images: [TryOn2DViewAngle: Data] = [:]
            for angle in TryOn2DViewAngle.allCases {
                let url = dir.appendingPathComponent("\(angle.fileName).jpg")
                if let data = try? Data(contentsOf: url) { images[angle] = data }
            }
            guard images[.front] != nil else { return nil }
            let created = (try? dir.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? Date()
            return LegacySet(signature: dir.lastPathComponent, directory: dir, createdAt: created, images: images)
        }
    }

    static func removeLegacyDirectory(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}

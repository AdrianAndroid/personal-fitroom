import Foundation
import UIKit

/// 成品存储：临时缓存在 `Caches/tryon/<签名>/`，持久成品在
/// `Application Support/FitRoom/Results/<成品 id>/`，两者都是 8 张方位图。
///
/// - 临时缓存可被系统清理，设置页可一键清，不影响已保存成品；
/// - 持久成品由 `SavedResult` 索引，下次打开「成品」Tab 直接显示；
/// - 目录名用本地签名或本地 UUID，App 里不出现服务端编号。
enum TryOn2DCache {
    /// 8 个方位，顺序与 `TryOn2DViewAngle.allCases` 一致
    static let angles = TryOn2DViewAngle.allCases

    static var root: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("tryon", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 持久成品根目录（不会被系统当缓存清掉）
    static var resultsRoot: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("FitRoom/Results", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 稳定签名：FNV-1a 64，跨进程一致（不能用 Swift 的 hashValue）
    static func signature(
        avatar: String?,
        top: String,
        bottom: String,
        shoes: String,
        bag: String?,
        eyewear: String?
    ) -> String {
        let raw = [avatar ?? "-", top, bottom, shoes, bag ?? "-", eyewear ?? "-"].joined(separator: "|")
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in raw.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(format: "s%016llx", hash)
    }

    static func directory(_ signature: String) -> URL {
        root.appendingPathComponent(signature, isDirectory: true)
    }

    /// 一套成品是否至少有一张（以正面为准）
    static func hasSet(_ signature: String) -> Bool {
        FileManager.default.fileExists(
            atPath: directory(signature).appendingPathComponent("\(TryOn2DViewAngle.front.fileName).jpg").path
        )
    }

    static func image(_ signature: String, angle: TryOn2DViewAngle) -> UIImage? {
        let url = directory(signature).appendingPathComponent("\(angle.fileName).jpg")
        guard FileManager.default.fileExists(atPath: url.path) else {
            // 缺这个方位但有正面：退到正面，避免整块画布空掉
            guard angle != .front else { return nil }
            return image(signature, angle: .front)
        }
        return UIImage(contentsOfFile: url.path)
    }

    @discardableResult
    static func store(_ signature: String, angle: TryOn2DViewAngle, data: Data) -> Bool {
        let dir = directory(signature)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        do {
            try data.write(to: dir.appendingPathComponent("\(angle.fileName).jpg"), options: .atomic)
            return true
        } catch {
            print("[FitRoom] 成品写入失败 \(signature)/\(angle.fileName)：\(error)")
            return false
        }
    }

    /// 清空全部临时成品缓存，返回删掉的套数；不影响已保存成品
    @discardableResult
    static func clear() -> Int {
        let fm = FileManager.default
        let names = (try? fm.contentsOfDirectory(atPath: root.path)) ?? []
        var removed = 0
        for name in names where !name.hasPrefix(".") {
            if (try? fm.removeItem(at: root.appendingPathComponent(name))) != nil { removed += 1 }
        }
        return removed
    }

    // MARK: - 持久成品

    static func resultsDirectory(_ id: UUID) -> URL {
        resultsRoot.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    static func hasResultSet(_ id: UUID) -> Bool {
        FileManager.default.fileExists(
            atPath: resultsDirectory(id).appendingPathComponent("\(TryOn2DViewAngle.front.fileName).jpg").path
        )
    }

    static func resultImage(_ id: UUID, angle: TryOn2DViewAngle) -> UIImage? {
        let url = resultsDirectory(id).appendingPathComponent("\(angle.fileName).jpg")
        guard FileManager.default.fileExists(atPath: url.path) else {
            guard angle != .front else { return nil }
            return resultImage(id, angle: .front)
        }
        return UIImage(contentsOfFile: url.path)
    }

    @discardableResult
    static func storeResult(_ id: UUID, angle: TryOn2DViewAngle, data: Data) -> Bool {
        let dir = resultsDirectory(id)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        do {
            try data.write(to: dir.appendingPathComponent("\(angle.fileName).jpg"), options: .atomic)
            return true
        } catch {
            print("[FitRoom] 成品保存失败 \(id)/\(angle.fileName)：\(error)")
            return false
        }
    }

    /// 把一次服务生成的临时缓存 8 方位图复制进持久成品目录，返回写入张数
    @discardableResult
    static func copyCacheToResult(signature: String, id: UUID) -> Int {
        let fm = FileManager.default
        let source = directory(signature)
        let target = resultsDirectory(id)
        try? fm.createDirectory(at: target, withIntermediateDirectories: true)
        var written = 0
        for angle in angles {
            let from = source.appendingPathComponent("\(angle.fileName).jpg")
            guard let data = try? Data(contentsOf: from),
                  storeResult(id, angle: angle, data: data) else { continue }
            written += 1
        }
        return written
    }

    static func deleteResult(_ id: UUID) {
        try? FileManager.default.removeItem(at: resultsDirectory(id))
    }

    struct Stats: Equatable {
        var sets: Int
        var images: Int
        var megabytes: Double
    }

    static var stats: Stats {
        let fm = FileManager.default
        let sets = ((try? fm.contentsOfDirectory(atPath: root.path)) ?? []).filter { !$0.hasPrefix(".") }
        var images = 0
        var bytes: Int64 = 0
        for name in sets {
            let dir = root.appendingPathComponent(name)
            let files = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
            for file in files where file.hasSuffix(".jpg") {
                images += 1
                if let attrs = try? fm.attributesOfItem(atPath: dir.appendingPathComponent(file).path),
                   let size = attrs[.size] as? Int64 {
                    bytes += size
                }
            }
        }
        return Stats(sets: sets.count, images: images, megabytes: Double(bytes) / 1_048_576)
    }
}

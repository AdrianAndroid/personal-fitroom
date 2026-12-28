import Foundation
import UIKit

/// 成品存储：只放 `Caches/tryon/<签名>/`，每套 8 张方位图。
///
/// - 成品唯一来源是服务返回；App 不另存一份，也不进库；
/// - 可被系统清理，设置页也能一键清；
/// - 目录名用本地签名，App 里不出现服务端编号。
enum TryOn2DCache {
    /// 8 个方位，顺序与 `TryOn2DViewAngle.allCases` 一致
    static let angles = TryOn2DViewAngle.allCases

    /// 目录版本：服务端改成「按图片认单品」之前存下来的成品全是同一套默认图，
    /// 留着会盖住新结果。换目录名让老缓存整体失效，旧目录顺手删掉。
    private static let folderName = "tryon-v2"
    private static let legacyFolderName = "tryon"

    static var root: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let legacy = base.appendingPathComponent(legacyFolderName, isDirectory: true)
        if FileManager.default.fileExists(atPath: legacy.path) {
            try? FileManager.default.removeItem(at: legacy)
        }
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

    /// 清空全部成品缓存，返回删掉的套数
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

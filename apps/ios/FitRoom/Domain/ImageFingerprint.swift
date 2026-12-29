import CoreGraphics
import UIKit

/// 结构指纹：16×16 dHash（256 bit）。
///
/// 做法：缩到 17×16 灰度，逐行比较相邻像素，左比右亮记 1，共 16×16 = 256 位。
/// 与试穿服务同算法，只用于「同一张图别重复入库」的判断，不进组合签名。
struct ImageFingerprint: Equatable {
    /// 4 × 64 = 256 位
    let words: [UInt64]

    static let empty = ImageFingerprint(words: [0, 0, 0, 0])

    static func make(_ image: UIImage) -> ImageFingerprint {
        guard let cgImage = image.cgImage else { return .empty }
        let width = 17
        let height = 16
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return .empty }
        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var words = [UInt64](repeating: 0, count: 4)
        var bit = 0
        for y in 0..<height {
            for x in 0..<(width - 1) {
                let left = pixels[y * width + x]
                let right = pixels[y * width + x + 1]
                if left > right {
                    words[bit / 64] |= (1 << UInt64(63 - bit % 64))
                }
                bit += 1
            }
        }
        return ImageFingerprint(words: words)
    }

    func distance(to other: ImageFingerprint) -> Int {
        guard words.count == other.words.count else { return 256 }
        var total = 0
        for index in words.indices {
            total += (words[index] ^ other.words[index]).nonzeroBitCount
        }
        return total
    }
}

/// 录入时的重复判断：只在「同类型 + 同槽位」里比，且只比双方都有的方位。
///
/// 命中要同时满足（见规格 `tryon-cache-identity`）：
/// 1. 最近距离 ≤ 12；
/// 2. 比次优项至少好 20（差得不够明显就当没命中，避免把两件相似的白 T 认成一件）。
enum DuplicateFinder {
    static let threshold = 12
    static let margin = 20

    struct Match {
        let item: WardrobeItem
        let distance: Int
    }

    static func match(for draft: ImportDraft, repository: ItemRepository = .shared) -> Match? {
        let picked = draft.images.filter { $0.angle != nil }
        guard !picked.isEmpty else { return nil }

        var distances: [(WardrobeItem, Int)] = []
        for item in repository.allItems() {
            guard item.kind == draft.kind else { continue }
            if draft.kind == .garment || draft.kind == .accessory, item.slot != draft.slot { continue }
            guard let best = minDistance(item: item, images: picked, repository: repository) else { continue }
            distances.append((item, best))
        }
        distances.sort { $0.1 < $1.1 }
        guard let best = distances.first, best.1 <= threshold else { return nil }
        if distances.count > 1, distances[1].1 - best.1 < margin { return nil }
        return Match(item: best.0, distance: best.1)
    }

    /// 这件已有素材和本次录入之间最近的一次距离（只在共有方位上比）
    private static func minDistance(item: WardrobeItem, images: [ImportImage], repository: ItemRepository) -> Int? {
        var best: Int?
        for image in images {
            guard let angle = image.angle,
                  let existingView = item.views[angle.fileName],
                  let url = repository.imageURL(for: item, relativePath: existingView.path),
                  let existing = UIImage(contentsOfFile: url.path),
                  let incoming = UIImage(data: image.data)
            else { continue }
            let distance = ImageFingerprint.make(incoming)
                .distance(to: ImageFingerprint.make(existing))
            if best == nil || distance < best! { best = distance }
        }
        return best
    }
}

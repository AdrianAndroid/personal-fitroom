import Foundation
import UIKit

/// 一张 2D 搭配成片：用 AI 换装把真实单品穿到写真数字人身上，离线生成后随包发布。
struct OutfitLook: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let image: String
    let engine: String
    let cost: String
    /// 这套成片用到的单品 id，用来在详情里显示中文名
    let garments: [String]

    var garmentNames: [String] {
        garments.map { GarmentCatalog.asset(id: $0)?.name ?? $0 }
    }
}

enum OutfitLookLibrary {
    private static var cache: [OutfitLook]?

    /// 从 bundle 读取 `Outfits/outfits.json`，失败返回空数组（界面显示空态，不崩）
    static func all() -> [OutfitLook] {
        if let cache { return cache }
        guard let url = Bundle.main.url(forResource: "outfits", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            print("[FitRoom] 缺少成片清单 outfits.json")
            cache = []
            return []
        }
        do {
            let payload = try JSONDecoder().decode(Payload.self, from: data)
            cache = payload.items
            return payload.items
        } catch {
            print("[FitRoom] 成片清单解析失败：\(error)")
            cache = []
            return []
        }
    }

    private struct Payload: Decodable {
        let items: [OutfitLook]
    }
}

/// 成片图片按 URL 读取：`UIImage(named:)` 对 bundle 根目录的散装 jpg 不可靠（同服装纹理）
@MainActor
enum OutfitLookImages {
    private static var cache: [String: UIImage] = [:]

    static func image(_ fileName: String) -> UIImage? {
        if let hit = cache[fileName] { return hit }
        guard let url = Bundle.main.url(forResource: fileName, withExtension: nil),
              let image = UIImage(contentsOfFile: url.path) else {
            print("[FitRoom] 缺少成片图片 \(fileName)")
            return nil
        }
        cache[fileName] = image
        return image
    }
}

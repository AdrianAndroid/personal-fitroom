import RealityKit
import UIKit

/// 真实服装素材的运行时加载。
///
/// 素材是散装在 bundle 根目录的 jpg，`UIImage(named:)` 对散装 jpg 不保证命中
/// （实测在模拟器/真机上都会返回 nil），因此统一按 URL 读取，并各自做一次缓存。
@MainActor
enum GarmentTextures {
    private static var thumbnails: [String: UIImage] = [:]
    private static var atlases: [String: TextureResource] = [:]
    private static var atlasImages: [String: UIImage] = [:]

    /// 单品列表用的缩略图（正面）
    static func thumbnail(_ textureID: String) -> UIImage? {
        if let hit = thumbnails[textureID] { return hit }
        guard let url = url(textureID, suffix: "thumb"),
              let image = UIImage(contentsOfFile: url.path) else {
            print("[FitRoom] 缺少缩略图 \(textureID)-thumb.jpg")
            return nil
        }
        thumbnails[textureID] = image
        return image
    }

    /// 贴到衣物网格上的图集（左半正面 + 右半背面）
    static func atlas(_ textureID: String) -> TextureResource? {
        if let hit = atlases[textureID] { return hit }
        guard let url = url(textureID, suffix: "atlas"),
              let texture = try? TextureResource.load(contentsOf: url) else {
            print("[FitRoom] 缺少图集 \(textureID)-atlas.jpg")
            return nil
        }
        atlases[textureID] = texture
        return texture
    }

    /// 单品大图：图集左半是正面、右半是背面，UI 里按需要裁一半铺满
    static func side(_ textureID: String, back: Bool = false) -> UIImage? {
        guard let atlas = atlasImage(textureID), let source = atlas.cgImage else { return nil }
        let halfWidth = source.width / 2
        let rect = CGRect(x: back ? halfWidth : 0, y: 0, width: halfWidth, height: source.height)
        guard let cropped = source.cropping(to: rect) else { return nil }
        return UIImage(cgImage: cropped, scale: atlas.scale, orientation: atlas.imageOrientation)
    }

    private static func atlasImage(_ textureID: String) -> UIImage? {
        if let hit = atlasImages[textureID] { return hit }
        guard let url = url(textureID, suffix: "atlas"),
              let image = UIImage(contentsOfFile: url.path) else {
            print("[FitRoom] 缺少图集 \(textureID)-atlas.jpg")
            return nil
        }
        atlasImages[textureID] = image
        return image
    }

    private static func url(_ textureID: String, suffix: String) -> URL? {
        Bundle.main.url(forResource: "\(textureID)-\(suffix)", withExtension: "jpg")
    }
}

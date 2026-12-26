import Foundation
import UIKit

/// 一个已生成的 2D 试穿透组合：上衣 + 下装 + 鞋 → 一张图
struct TryOn2DCombo: Codable, Hashable {
    let top: String
    let bottom: String
    let shoes: String
    let image: String

    static func key(top: String, bottom: String, shoes: String) -> String {
        "\(top)|\(bottom)|\(shoes)"
    }

    var key: String { Self.key(top: top, bottom: bottom, shoes: shoes) }

    /// 八方位图目录名：`image` 是 `dh-jn-af1.jpg`，目录按套名 `dh-jn-af1` 分
    var folderName: String {
        image.hasSuffix(".jpg") ? String(image.dropLast(4)) : (image as NSString).deletingPathExtension
    }
}

/// 2D 试穿的 8 个观察方位。声明顺序就是顺时针顺序：正 → 右前45 → 正右 → 后右45 → 正背 → 后左45 → 正左 → 左前45。
///
/// 文件名与 `assets/tryon2d-views/manifest.json` 的 `views` 一致；正视图直接复用 `TryOn2D/<组合>.jpg`。
enum TryOn2DViewAngle: String, CaseIterable, Identifiable, Codable {
    case front
    case frontRight45
    case right
    case backRight45
    case back
    case backLeft45
    case left
    case frontLeft45

    var id: String { rawValue }

    var fileName: String {
        switch self {
        case .front: "front"
        case .frontRight45: "fr45"
        case .right: "right"
        case .backRight45: "br45"
        case .back: "back"
        case .backLeft45: "bl45"
        case .left: "left"
        case .frontLeft45: "fl45"
        }
    }

    var title: String {
        switch self {
        case .front: "正视图"
        case .frontRight45: "右前45"
        case .right: "正右"
        case .backRight45: "后右45"
        case .back: "正背"
        case .backLeft45: "后左45"
        case .left: "正左"
        case .frontLeft45: "左前45"
        }
    }

    /// 罗盘小格里的两字标签
    var shortTitle: String {
        switch self {
        case .front: "正"
        case .frontRight45: "右前"
        case .right: "右"
        case .backRight45: "后右"
        case .back: "背"
        case .backLeft45: "后左"
        case .left: "左"
        case .frontLeft45: "左前"
        }
    }

    var isFront: Bool { self == .front }

    var next: TryOn2DViewAngle {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self) else { return .front }
        return all[(index + 1) % all.count]
    }

    var previous: TryOn2DViewAngle {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self) else { return .front }
        return all[(index + all.count - 1) % all.count]
    }

    /// 3×3 罗盘落点（行列从 0 起）：第一行后三方位、第二行左右两侧、第三行前两侧
    var compassCell: (row: Int, column: Int) {
        switch self {
        case .backLeft45: (0, 0)
        case .back: (0, 1)
        case .backRight45: (0, 2)
        case .left: (1, 0)
        case .front: (1, 1)
        case .right: (1, 2)
        case .frontLeft45: (2, 0)
        case .frontRight45: (2, 2)
        }
    }
}

/// 2D 试穿可切换的三个类别（外套/包/眼镜暂未纳入矩阵）
enum TryOn2DSlot: String, CaseIterable, Identifiable {
    case top
    case bottom
    case shoes

    var id: String { rawValue }

    var garmentSlot: GarmentSlot {
        switch self {
        case .top: .top
        case .bottom: .bottom
        case .shoes: .shoes
        }
    }

    var title: String { garmentSlot.displayName }
    var symbolName: String { garmentSlot.symbolName }
}

@MainActor
enum TryOn2DLibrary {
    private static var loaded = false
    private static var combosByKey: [String: TryOn2DCombo] = [:]
    private static var optionsBySlot: [TryOn2DSlot: [GarmentAsset]] = [:]
    private static var images: [String: UIImage] = [:]
    /// 按「组合#方位」缓存的方位图（正面就是 images 那张，不重复存）
    private static var angleImages: [String: UIImage] = [:]
    /// 已知缺图的「组合#方位」，避免反复查 Bundle
    private static var missingAngles: Set<String> = Set()

    static var isEmpty: Bool { allCombos.isEmpty }

    static var allCombos: [TryOn2DCombo] {
        ensureLoaded()
        return Array(combosByKey.values).sorted { $0.image < $1.image }
    }

    static func options(for slot: TryOn2DSlot) -> [GarmentAsset] {
        ensureLoaded()
        return optionsBySlot[slot] ?? []
    }

    static func combo(top: String, bottom: String, shoes: String) -> TryOn2DCombo? {
        ensureLoaded()
        return combosByKey[TryOn2DCombo.key(top: top, bottom: bottom, shoes: shoes)]
    }

    static func image(for combo: TryOn2DCombo) -> UIImage? {
        if let hit = images[combo.image] { return hit }
        guard let url = Bundle.main.url(forResource: combo.image, withExtension: nil),
              let image = UIImage(contentsOfFile: url.path) else {
            print("[FitRoom] 缺少 2D 组合图 \(combo.image)")
            return nil
        }
        images[combo.image] = image
        return image
    }

    /// 按方位取图：正面用 `TryOn2D/<组合>.jpg`，其余找 `Views/<组合>/<方位>.jpg`；缺图回落正面。
    static func image(for combo: TryOn2DCombo, angle: TryOn2DViewAngle) -> UIImage? {
        guard !angle.isFront else { return image(for: combo) }
        let key = "\(combo.folderName)#\(angle.rawValue)"
        if let hit = angleImages[key] { return hit }
        if !missingAngles.contains(key),
           let url = angleURL(set: combo.folderName, angle: angle),
           let image = UIImage(contentsOfFile: url.path) {
            angleImages[key] = image
            return image
        }
        missingAngles.insert(key)
        return image(for: combo)
    }

    /// 八方位图是否随包打进来（没同步过资源就是 false）
    static var hasAngleImages: Bool {
        guard let base = Bundle.main.resourceURL else { return false }
        var isDirectory: ObjCBool = false
        let path = base.appendingPathComponent("Views").path
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    private static func angleURL(set: String, angle: TryOn2DViewAngle) -> URL? {
        guard let base = Bundle.main.resourceURL else { return nil }
        let url = base
            .appendingPathComponent("Views")
            .appendingPathComponent(set)
            .appendingPathComponent("\(angle.fileName).jpg")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private static func ensureLoaded() {
        guard !loaded else { return }
        loaded = true
        guard let url = Bundle.main.url(forResource: "combos", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            print("[FitRoom] 缺少 2D 组合清单 combos.json")
            return
        }
        do {
            let payload = try JSONDecoder().decode(Payload.self, from: data)
            for combo in payload.items {
                combosByKey[combo.key] = combo
            }
            // 选项顺序按清单里的 slots 顺序，再映射成 GarmentAsset
            optionsBySlot[.top] = payload.slots.top.compactMap { GarmentCatalog.asset(id: $0) }
            optionsBySlot[.bottom] = payload.slots.bottom.compactMap { GarmentCatalog.asset(id: $0) }
            optionsBySlot[.shoes] = payload.slots.shoes.compactMap { GarmentCatalog.asset(id: $0) }
        } catch {
            print("[FitRoom] 2D 组合清单解析失败：\(error)")
        }
    }

    private struct Payload: Decodable {
        struct Slots: Decodable {
            let top: [String]
            let bottom: [String]
            let shoes: [String]
        }

        let slots: Slots
        let items: [TryOn2DCombo]
    }
}

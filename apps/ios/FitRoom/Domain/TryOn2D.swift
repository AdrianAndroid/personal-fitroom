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
/// 文件名与 `assets/tryon2d-views/manifest.json` 的 `views` 一致；取图一律走 `Views/<目录>/<方位>.jpg`。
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

/// 2D 试穿可切换的类别：外套按「上装维度」参与组合，包/眼镜走独立的解析链
enum TryOn2DSlot: String, CaseIterable, Identifiable {
    case top
    case outerwear
    case bottom
    case shoes
    case bag
    case eyewear

    var id: String { rawValue }

    var garmentSlot: GarmentSlot {
        switch self {
        case .top: .top
        case .outerwear: .outerwear
        case .bottom: .bottom
        case .shoes: .shoes
        case .bag: .bag
        case .eyewear: .eyewear
        }
    }

    var title: String { garmentSlot.displayName }
    var symbolName: String { garmentSlot.symbolName }

    /// 配饰可以「不背 / 不戴」，其它类别必选
    var clearTitle: String? {
        switch self {
        case .bag: "不背"
        case .eyewear: "不戴"
        default: nil
        }
    }

    var clearSymbol: String {
        switch self {
        case .bag: "handbag"
        case .eyewear: "eye.slash"
        default: "xmark"
        }
    }
}

/// 一次解析的结果：用哪个目录取图，以及「哪个部位是替身」的提示
struct TryOn2DResolution {
    let folder: String?
    let note: String?
    /// 是否完全命中：false 表示这张图有部位是替身（基座不一样）
    let exact: Bool

    static let missing = TryOn2DResolution(folder: nil, note: nil, exact: false)

    var isAvailable: Bool { folder != nil }

    init(folder: String?, note: String?, exact: Bool = true) {
        self.folder = folder
        self.note = note
        self.exact = exact
    }
}

@MainActor
enum TryOn2DLibrary {
    private static var loaded = false
    private static var combosByKey: [String: TryOn2DCombo] = [:]
    private static var optionsBySlot: [TryOn2DSlot: [GarmentAsset]] = [:]
    /// 单品 id → 目录里的短代号（combos.json 的 codes）
    private static var codes: [String: String] = [:]
    /// 配件层整人图固定穿的基座组合
    private static var accessoryBase = "gt-jn-af1"
    /// 已知存在的目录，避免反复查 Bundle
    private static var availableFolders: Set<String> = []
    /// 按「目录#方位」缓存的图
    private static var images: [String: UIImage] = [:]
    /// 已知缺图的「目录#方位」
    private static var missingAngles: Set<String> = Set()
    /// Views 下一级目录名（懒加载一次，供「这个包/镜有没有图」判断）
    private static var cachedTopLevelFolders: [String] = []
    /// 包内素材统计（设置页「关于」用）
    private static var cachedBundleStats: BundleStats?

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

    static func code(for assetID: String) -> String? {
        ensureLoaded()
        return codes[assetID]
    }

    // MARK: - 解析

    /// 选了什么就尽量给什么：包 → 包×上装 → 长背带包 → 眼镜 → 净搭配，先命中先用。
    /// 命中图与当前选择不完全一致时，`note` 说明哪个部位是替身。
    static func resolve(
        top: String,
        bottom: String,
        shoes: String,
        bag: String?,
        eyewear: String?
    ) -> TryOn2DResolution {
        ensureLoaded()
        guard let topCode = codes[top], let bottomCode = codes[bottom], let shoesCode = codes[shoes] else {
            return .missing
        }
        let base = "\(topCode)-\(bottomCode)-\(shoesCode)"
        let bagCode = bag.flatMap { codes[$0] }
        let eyewearCode = eyewear.flatMap { codes[$0] }

        // 1. 长背带包 × 下装：只有上装正好是灰色短袖时（b28 的基座）才用这张，下装能精确命中
        //    上装换成别的，包×上装那张上衣更准，交给下面的分支
        // 下装不是牛仔裤时 b28 的下装是精确的、bagfit 的下装是替身，优先 b28；
        // 牛仔裤时两者下装都准，就比上装：只有灰短袖时 b28 才精确，否则让 bagfit 上（上衣精确）
        if let bagCode, bagCode == "brooklyn28", shoesCode == "af1",
           bottomCode != "jn" || topCode == "gt",
           hasFolder("b28-\(bottomCode)-\(shoesCode)") {
            var notes: [String] = []
            if topCode != "gt" { notes.append("长背带包的效果图基于灰色短袖，上装是替身") }
            if eyewearCode != nil { notes.append("这张图没戴墨镜") }
            return TryOn2DResolution(
                folder: "b28-\(bottomCode)-\(shoesCode)",
                note: notes.isEmpty ? nil : notes.joined(separator: "，"),
                exact: topCode == "gt" && eyewearCode == nil
            )
        }

        // 2. 包 × 上装：基座就是 牛仔裤 + 白 AF1，完全命中
        if let bagCode, bottomCode == "jn", shoesCode == "af1",
           hasFolder("bagfit-\(bagCode)-\(topCode)") {
            if eyewearCode != nil {
                return TryOn2DResolution(folder: "bagfit-\(bagCode)-\(topCode)", note: "这张图没戴墨镜", exact: false)
            }
            return TryOn2DResolution(folder: "bagfit-\(bagCode)-\(topCode)", note: nil)
        }

        // 3. 包 × 上装但下装/鞋对不上：仍给包的效果图，提示替身
        if let bagCode, hasFolder("bagfit-\(bagCode)-\(topCode)") {
            var notes = ["包的效果图基于牛仔裤 + 白 AF1"]
            if eyewearCode != nil { notes.append("这张图没戴墨镜") }
            return TryOn2DResolution(
                folder: "bagfit-\(bagCode)-\(topCode)",
                note: notes.joined(separator: "，"),
                exact: false
            )
        }

        // 4. 眼镜（这一批固定 灰短袖 + 牛仔裤 + 白 AF1）
        if let eyewearCode, bagCode == nil, base == accessoryBase,
           hasFolder("accessories/eyewear-\(eyewearCode)") {
            return TryOn2DResolution(folder: "accessories/eyewear-\(eyewearCode)", note: nil)
        }

        // 5. 净搭配
        if hasFolder(base) {
            let hasAccessory = bagCode != nil || eyewearCode != nil
            var notes: [String] = []
            if hasAccessory { notes.append("这套没有包/眼镜的效果图，显示净搭配") }
            if topCode == "bj" || topCode == "ot" { notes.append("外套内搭固定浅灰短袖") }
            return TryOn2DResolution(
                folder: base,
                note: notes.isEmpty ? nil : notes.joined(separator: "，"),
                exact: !hasAccessory
            )
        }

        return .missing
    }

    /// 这套选择能不能直接出图（没有任何替身）；选择器用它来筛「可选搭配」
    static func isExact(top: String, bottom: String, shoes: String, bag: String?, eyewear: String?) -> Bool {
        resolve(top: top, bottom: bottom, shoes: shoes, bag: bag, eyewear: eyewear).exact
    }

    /// 有没有图（含替身图）
    static func hasImage(top: String, bottom: String, shoes: String, bag: String?, eyewear: String?) -> Bool {
        resolve(top: top, bottom: bottom, shoes: shoes, bag: bag, eyewear: eyewear).isAvailable
    }

    /// 这个包有没有任意一张效果图（`bagfit-<包>-*` 只管上装，与下装/鞋无关）
    static func hasAnyImage(bag id: String) -> Bool {
        ensureLoaded()
        guard let code = codes[id] else { return false }
        return topLevelFolders.contains { $0.hasPrefix("bagfit-\(code)-") }
    }

    /// 这个眼镜有没有效果图（`accessories/eyewear-<镜>`）
    static func hasAnyImage(eyewear id: String) -> Bool {
        ensureLoaded()
        guard let code = codes[id] else { return false }
        return hasFolder("accessories/eyewear-\(code)")
    }

    /// 包内素材规模：多少个组合目录、多少张图
    struct BundleStats: Equatable {
        var folders: Int
        var images: Int
    }

    static var bundleStats: BundleStats {
        if let cachedBundleStats { return cachedBundleStats }
        var stats = BundleStats(folders: 0, images: 0)
        guard let base = Bundle.main.resourceURL else { return stats }
        let root = base.appendingPathComponent("Views").path
        func scan(_ dir: String) {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return }
            let jpgs = names.filter { $0.hasSuffix(".jpg") }
            if !jpgs.isEmpty {
                stats.folders += 1
                stats.images += jpgs.count
            }
            for name in names where !name.contains(".") {
                scan(dir + "/" + name)
            }
        }
        scan(root)
        cachedBundleStats = stats
        return stats
    }

    /// 配件层基座组合的可读名字，例如「灰色短袖 + 牛仔裤 + 白色 AF1」
    static var baseComboTitle: String {
        ensureLoaded()
        let names = accessoryBase.split(separator: "-").compactMap { piece -> String? in
            guard let assetID = codes.first(where: { $0.value == String(piece) })?.key else { return nil }
            return GarmentCatalog.asset(id: assetID)?.name
        }
        return names.isEmpty ? accessoryBase : names.joined(separator: " + ")
    }

    /// Views 下一级目录名（真机上直接从 bundle 列一次，不依赖 hasFolder 的惰性缓存）
    private static var topLevelFolders: [String] {
        if !cachedTopLevelFolders.isEmpty { return cachedTopLevelFolders }
        guard let base = Bundle.main.resourceURL else { return [] }
        let dir = base.appendingPathComponent("Views").path
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
        cachedTopLevelFolders = names.filter { !$0.contains(".") }
        return cachedTopLevelFolders
    }

    // MARK: - 取图

    // MARK: - 录入示例

    /// 录入空槽的方位示例：复用包内同姿势八方位（灰短袖 + 牛仔裤 + 白 AF1），不新增素材
    static let guideFolderName = "gt-jn-af1"

    private static var guideImages: [String: UIImage] = [:]
    private static var missingGuides: Set<String> = []

    /// 长边压到 600 的示例缩略图；缺图时返回 nil，调用方降级为纯色空槽
    /// 衣服录入只有正面 / 背面两格，示例用灰短袖平铺图集的左半（正）/ 右半（背）
    static func garmentGuideImage(_ angle: TryOn2DViewAngle, maxPixel: CGFloat = 600) -> UIImage? {
        guard angle == .front || angle == .back else { return nil }
        let key = "garment-guide#\(angle.fileName)#\(Int(maxPixel))"
        if let hit = guideImages[key] { return hit }
        guard !missingGuides.contains(key), let base = Bundle.main.resourceURL else {
            missingGuides.insert(key)
            return nil
        }
        // 单品图集在包里是拍平到根目录的（与 seed-items.json 的 path 一致），兼容 Garments/ 子目录两种布局
        let flat = base.appendingPathComponent("gray-tshirt-atlas.jpg")
        let nested = base
            .appendingPathComponent("Garments")
            .appendingPathComponent("gray-tshirt-atlas.jpg")
        let url = FileManager.default.fileExists(atPath: flat.path) ? flat : nested
        guard let data = try? Data(contentsOf: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            missingGuides.insert(key)
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel * 2,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let full = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            missingGuides.insert(key)
            return nil
        }
        let halfWidth = full.width / 2
        let rect = angle == .front
            ? CGRect(x: 0, y: 0, width: halfWidth, height: full.height)
            : CGRect(x: halfWidth, y: 0, width: full.width - halfWidth, height: full.height)
        guard let half = full.cropping(to: rect) else {
            missingGuides.insert(key)
            return nil
        }
        let image = UIImage(cgImage: half)
        guideImages[key] = image
        return image
    }

    static func guideImage(_ angle: TryOn2DViewAngle, maxPixel: CGFloat = 600) -> UIImage? {
        let key = "guide#\(angle.fileName)#\(Int(maxPixel))"
        if let hit = guideImages[key] { return hit }
        guard !missingGuides.contains(key),
              let url = angleURL(folder: guideFolderName, angle: angle) else {
            missingGuides.insert(key)
            return nil
        }
        guard let data = try? Data(contentsOf: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            missingGuides.insert(key)
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            missingGuides.insert(key)
            return nil
        }
        let image = UIImage(cgImage: cgImage)
        guideImages[key] = image
        return image
    }

    static func image(folder: String, angle: TryOn2DViewAngle) -> UIImage? {
        let key = "\(folder)#\(angle.fileName)"
        if let hit = images[key] { return hit }
        guard !missingAngles.contains(key),
              let url = angleURL(folder: folder, angle: angle),
              let image = UIImage(contentsOfFile: url.path) else {
            if !missingAngles.contains(key) { print("[FitRoom] 缺少 2D 图 \(folder)/\(angle.fileName).jpg") }
            missingAngles.insert(key)
            return nil
        }
        images[key] = image
        return image
    }

    static func image(for combo: TryOn2DCombo, angle: TryOn2DViewAngle) -> UIImage? {
        image(folder: combo.folderName, angle: angle)
    }

    /// 八方位图是否随包打进来（没同步过资源就是 false）
    static var hasAngleImages: Bool {
        guard let base = Bundle.main.resourceURL else { return false }
        var isDirectory: ObjCBool = false
        let path = base.appendingPathComponent("Views").path
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// 目录里的方位图 → 正面回落旧版顶层单图 → 都没有就是 nil
    private static func angleURL(folder: String, angle: TryOn2DViewAngle) -> URL? {
        guard let base = Bundle.main.resourceURL else { return nil }
        let viewURL = base
            .appendingPathComponent("Views")
            .appendingPathComponent(folder)
            .appendingPathComponent("\(angle.fileName).jpg")
        if FileManager.default.fileExists(atPath: viewURL.path) { return viewURL }
        guard angle.isFront else { return nil }
        let legacy = base
            .appendingPathComponent("TryOn2D")
            .appendingPathComponent("\(folder).jpg")
        return FileManager.default.fileExists(atPath: legacy.path) ? legacy : nil
    }

    private static func hasFolder(_ folder: String) -> Bool {
        if availableFolders.contains(folder) { return true }
        guard let base = Bundle.main.resourceURL else { return false }
        var isDirectory: ObjCBool = false
        let path = base
            .appendingPathComponent("Views")
            .appendingPathComponent(folder)
            .path
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return false
        }
        availableFolders.insert(folder)
        return true
    }

    // MARK: - 清单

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
            if let mapping = payload.codes { codes = mapping }
            if let base = payload.accessoryBase { accessoryBase = base }

            optionsBySlot[.top] = payload.slots.top.compactMap { GarmentCatalog.asset(id: $0) }
            optionsBySlot[.outerwear] = (payload.slots.outerwear ?? []).compactMap { GarmentCatalog.asset(id: $0) }
            optionsBySlot[.bottom] = payload.slots.bottom.compactMap { GarmentCatalog.asset(id: $0) }
            optionsBySlot[.shoes] = payload.slots.shoes.compactMap { GarmentCatalog.asset(id: $0) }
            optionsBySlot[.bag] = (payload.slots.bag ?? []).compactMap { GarmentCatalog.asset(id: $0) }
            optionsBySlot[.eyewear] = (payload.slots.eyewear ?? []).compactMap { GarmentCatalog.asset(id: $0) }
        } catch {
            print("[FitRoom] 2D 组合清单解析失败：\(error)")
        }
    }

    private struct Payload: Decodable {
        struct Slots: Decodable {
            let top: [String]
            let bottom: [String]
            let shoes: [String]
            let outerwear: [String]?
            let bag: [String]?
            let eyewear: [String]?
        }

        let slots: Slots
        let items: [TryOn2DCombo]
        let codes: [String: String]?
        let accessoryBase: String?
    }
}

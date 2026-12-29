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
    // MARK: - 可选项（全部来自我的录入，包里没有任何单品）

    static func options(for slot: TryOn2DSlot) -> [GarmentAsset] {
        GarmentCatalog.assets(for: slot.garmentSlot)
    }

    // MARK: - 成品：只认缓存

    /// 界面里传的是「旧编号」（选择器存下来的 id），请求落缓存用的是条目真实 `id`；两边必须先统一
    static func realID(_ id: String?) -> String? {
        guard let id, !id.isEmpty else { return nil }
        return ItemRepository.shared.item(legacyID: id)?.id ?? id
    }

    /// 当前选择对应的缓存签名（人像 + 五件单品），与出图请求用的同一套算法
    static func signature(
        top: String,
        bottom: String,
        shoes: String,
        bag: String?,
        eyewear: String?,
        avatar: String?
    ) -> String {
        TryOn2DCache.signature(
            avatar: realID(avatar),
            top: realID(top) ?? top,
            bottom: realID(bottom) ?? bottom,
            shoes: realID(shoes) ?? shoes,
            bag: realID(bag),
            eyewear: realID(eyewear))
    }

    /// 这套选择有没有已经生成过的成品；没有就是 `.missing`（要不要生成由页面决定）
    static func resolve(
        top: String,
        bottom: String,
        shoes: String,
        bag: String?,
        eyewear: String?,
        avatar: String? = nil
    ) -> TryOn2DResolution {
        let sig = signature(top: top, bottom: bottom, shoes: shoes, bag: bag, eyewear: eyewear, avatar: avatar)
        guard TryOn2DCache.hasSet(sig) else { return .missing }
        return TryOn2DResolution(folder: sig, note: nil, exact: true)
    }

    /// 本地没有成品清单，能不能出图由服务决定，所以不再预筛
    static func isExact(top: String, bottom: String, shoes: String, bag: String?, eyewear: String?) -> Bool {
        true
    }

    static func hasImage(top: String, bottom: String, shoes: String, bag: String?, eyewear: String?) -> Bool {
        resolve(top: top, bottom: bottom, shoes: shoes, bag: bag, eyewear: eyewear).isAvailable
    }

    static func hasAnyImage(bag id: String) -> Bool { true }
    static func hasAnyImage(eyewear id: String) -> Bool { true }

    // MARK: - 取图

    /// 成品图唯一读入口：`folder` 就是成品记录的 id（UUID 字符串），图在 `Results/<记录 id>/`
    static func image(folder: String, angle: TryOn2DViewAngle) -> UIImage? {
        guard let id = UUID(uuidString: folder) else { return nil }
        return ResultStore.image(id: id, angle: angle)
    }

    static func image(resultID: UUID, angle: TryOn2DViewAngle) -> UIImage? {
        ResultStore.image(id: resultID, angle: angle)
    }

    /// 是否已有任何成品（设置页与空态用）
    static func resultCount() -> Int {
        let base = ResultStore.root
        let entries = (try? FileManager.default.contentsOfDirectory(
            at: base,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        return entries.filter { !$0.lastPathComponent.hasSuffix(".tmp") }.count
    }
}

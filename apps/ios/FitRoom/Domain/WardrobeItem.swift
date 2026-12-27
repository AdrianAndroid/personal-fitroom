import Foundation

/// 一条 view 记录：相对来源根目录的路径 + 拼版裁剪提示。
///
/// 拼版裁剪是为了兼容历史素材：单品的正/背面是同一条 `*-atlas.jpg` 的左半与右半，
/// 在新模型里仍然表达成「两个 view」，只是各带一个 `crop`。
struct ItemView: Codable, Equatable {
    enum Crop: String, Codable {
        case left
        case right
    }

    var path: String
    var crop: Crop?

    init(path: String, crop: Crop? = nil) {
        self.path = path
        self.crop = crop
    }
}

enum WardrobeKind: String, Codable {
    case garment
    case accessory
    case avatar
    /// 一整套造型（整人效果图，多个方位），只展示不反推配方
    case look
}

enum WardrobeSource: String, Codable {
    /// 包内只读种子（内置素材）。只是来源标记，读取路径与用户录入完全一致。
    case seed
    /// 用户录入，落在 `Application Support/Library/`
    case user
}

/// 衣服、配件、人像统一的资源模型。
///
/// 内置素材是「一批种子数据」，与用户导入的东西用同一份 schema、同一条读取路径；
/// 区别只在 `source` 与它落在哪个根目录。
struct WardrobeItem: Codable, Equatable, Identifiable {
    var schemaVersion: Int = 1
    var id: String
    var source: WardrobeSource
    var kind: WardrobeKind
    /// 衣服/配件的槽位；人像没有槽位
    var slot: GarmentSlot?
    var name: String
    var detail: String
    var style: GarmentStyle?
    var colorID: String?
    /// 历史图集前缀（`<textureID>-atlas.jpg`）。新录入的 item 不放这里，改用 `views`。
    var textureID: String?
    /// 方位文件名（front/fl45/…）→ 图
    var views: [String: ItemView]
    var createdAt: Date?

    init(
        id: String,
        source: WardrobeSource,
        kind: WardrobeKind,
        slot: GarmentSlot? = nil,
        name: String,
        detail: String = "",
        style: GarmentStyle? = nil,
        colorID: String? = nil,
        textureID: String? = nil,
        views: [String: ItemView] = [:],
        createdAt: Date? = nil
    ) {
        self.id = id
        self.source = source
        self.kind = kind
        self.slot = slot
        self.name = name
        self.detail = detail
        self.style = style
        self.colorID = colorID
        self.textureID = textureID
        self.views = views
        self.createdAt = createdAt
    }

    var isAvatar: Bool { kind == .avatar }
    var isLook: Bool { kind == .look }

    /// 只有正面一张，UI 上要标「仅正面」
    var isFrontOnly: Bool {
        guard !views.isEmpty else { return false }
        return views.keys.allSatisfy { $0 == TryOn2DViewAngle.front.fileName }
    }

    func view(_ angle: TryOn2DViewAngle) -> ItemView? {
        views[angle.fileName]
    }

    /// 缺某个方位时退到最接近的已有方位：先同侧，再正面、背面，最后任意一张
    func closestView(to angle: TryOn2DViewAngle) -> (angle: TryOn2DViewAngle, view: ItemView)? {
        if let exact = view(angle) { return (angle, exact) }
        let sideOrder: [TryOn2DViewAngle]
        switch angle {
        case .front: sideOrder = [.frontLeft45, .frontRight45, .left, .right, .back]
        case .frontLeft45: sideOrder = [.front, .left, .frontRight45, .backLeft45, .back]
        case .frontRight45: sideOrder = [.front, .right, .frontLeft45, .backRight45, .back]
        case .left: sideOrder = [.frontLeft45, .backLeft45, .front, .back]
        case .right: sideOrder = [.frontRight45, .backRight45, .front, .back]
        case .backLeft45: sideOrder = [.left, .back, .backRight45, .frontLeft45, .front]
        case .backRight45: sideOrder = [.right, .back, .backLeft45, .frontRight45, .front]
        case .back: sideOrder = [.backLeft45, .backRight45, .left, .right, .front]
        }
        for candidate in sideOrder {
            if let hit = view(candidate) { return (candidate, hit) }
        }
        if let any = TryOn2DViewAngle.allCases.compactMap({ a in view(a).map { (a, $0) } }).first {
            return any
        }
        return nil
    }

    /// 旧快照里的裸 assetID（`top_gray_tshirt`）归一化成 `seed:` 前缀
    static func normalizedID(_ raw: String) -> String {
        raw.contains(":") ? raw : "seed:\(raw)"
    }
}

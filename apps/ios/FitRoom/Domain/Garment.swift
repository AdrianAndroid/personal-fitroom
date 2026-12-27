import Foundation

enum GarmentSlot: String, Codable, CaseIterable, Identifiable {
    case top
    case outerwear
    case bottom
    case shoes
    case bag
    case eyewear

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .top: "上衣"
        case .outerwear: "外套"
        case .bottom: "下装"
        case .shoes: "鞋"
        case .bag: "包"
        case .eyewear: "眼镜"
        }
    }

    var symbolName: String {
        switch self {
        case .top: "tshirt.fill"
        case .outerwear: "tshirt"
        case .bottom: "figure.stand"
        case .shoes: "shoe.fill"
        case .bag: "bag.fill"
        case .eyewear: "eyeglasses"
        }
    }

    /// 贴身类别需要跟随身体轮廓，配饰类别挂在固定解剖锚点上
    var isFitted: Bool {
        switch self {
        case .top, .outerwear, .bottom, .shoes: true
        case .bag, .eyewear: false
        }
    }
}

struct GarmentColor: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let hex: String

    static let all: [GarmentColor] = [
        GarmentColor(id: "paper", name: "米白", hex: "#E9E5DC"),
        GarmentColor(id: "black", name: "黑色", hex: "#242629"),
        GarmentColor(id: "navy", name: "深蓝", hex: "#2F4666"),
        GarmentColor(id: "denim", name: "牛仔蓝", hex: "#58789B"),
        GarmentColor(id: "sage", name: "鼠尾草绿", hex: "#899784"),
        GarmentColor(id: "clay", name: "陶土色", hex: "#B26B56")
    ]

    static func find(_ id: String) -> GarmentColor {
        all.first { $0.id == id } ?? all[0]
    }
}

enum GarmentStyle: String, Codable {
    // 上衣
    case basicTee
    case longSleeve
    case hoodie
    case vest
    // 外套
    case jacket
    case coat
    // 下装
    case straightJeans
    case shorts
    // 鞋
    case sneakers
    // 包
    case crossbodyBag
    case toteBag
    // 眼镜
    case sunglasses
}

struct GarmentAsset: Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
    let slot: GarmentSlot
    let style: GarmentStyle
    /// 正面+背面拼成的纹理图集，同时用它的正面当缩略图
    let textureID: String
    /// 保留字段：真实素材不再按颜色渲染，仅用于兼容旧快照
    let defaultColorID: String

    var defaultColor: GarmentColor {
        .find(defaultColorID)
    }
}

struct GarmentSelection: Codable, Equatable, Hashable {
    var assetID: String
    var colorID: String
}

extension GarmentAsset {
    var selection: GarmentSelection {
        GarmentSelection(assetID: id, colorID: defaultColorID)
    }
}

/// 衣橱内容只来自我的录入：包里没有内置单品，也没有内置图集。
enum GarmentCatalog {
    /// 单品唯一来源是我的录入（`ItemRepository`）；包里没有任何内置单品，空库就是空选择器。
    static var all: [GarmentAsset] { ItemRepository.shared.garments }

    /// 空衣橱时的占位（不给任何默认单品，避免「没录过却看见别人家的衣服」）
    static let placeholder = GarmentAsset(
        id: "",
        name: "衣橱还是空的",
        detail: "点左上角 ＋ 从相册录入",
        slot: .top,
        style: .basicTee,
        textureID: "",
        defaultColorID: "paper"
    )


    static func assets(for slot: GarmentSlot) -> [GarmentAsset] {
        all.filter { $0.slot == slot }
    }

    static func asset(id: String) -> GarmentAsset? {
        all.first { $0.id == id }
    }

    /// 「我的」= 用户录入（id 带 `user:` 前缀）。衣橱里要跟内置分开显示。
    static func myAssets(for slot: GarmentSlot) -> [GarmentAsset] {
        assets(for: slot).filter { $0.id.hasPrefix("user:") }
    }

    static func builtinAssets(for slot: GarmentSlot) -> [GarmentAsset] {
        assets(for: slot).filter { !$0.id.hasPrefix("user:") }
    }

    /// 首次启动的默认选择：从我的录入里取，每类第一件；空库就是空字典（不再硬编码内置单品）
    static var defaultSelections: [GarmentSlot: GarmentSelection] {
        var result: [GarmentSlot: GarmentSelection] = [:]
        for slot in [GarmentSlot.top, .bottom, .shoes] {
            if let first = assets(for: slot).first { result[slot] = first.selection }
        }
        return result
    }
}

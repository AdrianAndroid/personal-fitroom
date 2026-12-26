import Foundation

enum GarmentSlot: String, Codable, CaseIterable, Identifiable {
    case top
    case outerwear
    case bottom
    case shoes
    case bag
    case eyewear
    case headwear

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .top: "上衣"
        case .outerwear: "外套"
        case .bottom: "下装"
        case .shoes: "鞋"
        case .bag: "包"
        case .eyewear: "眼镜"
        case .headwear: "帽子"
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
        case .headwear: "graduationcap.fill"
        }
    }

    /// 贴身类别需要跟随身体轮廓，配饰类别挂在固定解剖锚点上
    var isFitted: Bool {
        switch self {
        case .top, .outerwear, .bottom, .shoes: true
        case .bag, .eyewear, .headwear: false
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
    case hoodie
    // 外套
    case jacket
    case coat
    // 下装
    case straightJeans
    case shorts
    case skirt
    // 鞋
    case sneakers
    case boots
    // 包
    case crossbodyBag
    case toteBag
    // 眼镜
    case sunglasses
    // 帽子
    case cap
}

struct GarmentAsset: Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
    let slot: GarmentSlot
    let style: GarmentStyle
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

enum GarmentCatalog {
    static let all: [GarmentAsset] = [
        GarmentAsset(
            id: "top_basic_tee",
            name: "基础 T 恤",
            detail: "轻薄短袖 · 占位模型",
            slot: .top,
            style: .basicTee,
            defaultColorID: "paper"
        ),
        GarmentAsset(
            id: "top_soft_hoodie",
            name: "宽松卫衣",
            detail: "长袖廓形 · 占位模型",
            slot: .top,
            style: .hoodie,
            defaultColorID: "sage"
        ),
        GarmentAsset(
            id: "outerwear_denim_jacket",
            name: "牛仔夹克",
            detail: "短款开襟 · 占位模型",
            slot: .outerwear,
            style: .jacket,
            defaultColorID: "denim"
        ),
        GarmentAsset(
            id: "outerwear_long_coat",
            name: "长风衣",
            detail: "及膝廓形 · 占位模型",
            slot: .outerwear,
            style: .coat,
            defaultColorID: "clay"
        ),
        GarmentAsset(
            id: "bottom_straight_jeans",
            name: "直筒长裤",
            detail: "常规版型 · 占位模型",
            slot: .bottom,
            style: .straightJeans,
            defaultColorID: "denim"
        ),
        GarmentAsset(
            id: "bottom_relaxed_shorts",
            name: "休闲短裤",
            detail: "及膝版型 · 占位模型",
            slot: .bottom,
            style: .shorts,
            defaultColorID: "clay"
        ),
        GarmentAsset(
            id: "bottom_a_line_skirt",
            name: "A 字半裙",
            detail: "高腰伞摆 · 占位模型",
            slot: .bottom,
            style: .skirt,
            defaultColorID: "black"
        ),
        GarmentAsset(
            id: "shoes_daily_sneakers",
            name: "日常运动鞋",
            detail: "低帮鞋型 · 占位模型",
            slot: .shoes,
            style: .sneakers,
            defaultColorID: "paper"
        ),
        GarmentAsset(
            id: "shoes_ankle_boots",
            name: "短靴",
            detail: "高帮鞋型 · 占位模型",
            slot: .shoes,
            style: .boots,
            defaultColorID: "black"
        ),
        GarmentAsset(
            id: "bag_crossbody",
            name: "斜挎包",
            detail: "小号方包 · 占位模型",
            slot: .bag,
            style: .crossbodyBag,
            defaultColorID: "clay"
        ),
        GarmentAsset(
            id: "bag_tote",
            name: "托特包",
            detail: "大容量手提 · 占位模型",
            slot: .bag,
            style: .toteBag,
            defaultColorID: "paper"
        ),
        GarmentAsset(
            id: "eyewear_sunglasses",
            name: "黑框墨镜",
            detail: "方框镜型 · 占位模型",
            slot: .eyewear,
            style: .sunglasses,
            defaultColorID: "black"
        ),
        GarmentAsset(
            id: "headwear_cap",
            name: "棒球帽",
            detail: "弯檐鸭舌 · 占位模型",
            slot: .headwear,
            style: .cap,
            defaultColorID: "navy"
        )
    ]

    static func assets(for slot: GarmentSlot) -> [GarmentAsset] {
        all.filter { $0.slot == slot }
    }

    static func asset(id: String) -> GarmentAsset? {
        all.first { $0.id == id }
    }

    static let defaultSelections: [GarmentSlot: GarmentSelection] = [
        .top: GarmentCatalog.asset(id: "top_basic_tee")!.selection,
        .bottom: GarmentCatalog.asset(id: "bottom_straight_jeans")!.selection,
        .shoes: GarmentCatalog.asset(id: "shoes_daily_sneakers")!.selection
    ]
}

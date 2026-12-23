import Foundation

enum GarmentSlot: String, Codable, CaseIterable, Identifiable {
    case top
    case bottom
    case shoes

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .top: "上衣"
        case .bottom: "下装"
        case .shoes: "鞋"
        }
    }

    var symbolName: String {
        switch self {
        case .top: "tshirt.fill"
        case .bottom: "figure.stand"
        case .shoes: "shoe.fill"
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
    case basicTee
    case hoodie
    case straightJeans
    case shorts
    case sneakers
    case boots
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

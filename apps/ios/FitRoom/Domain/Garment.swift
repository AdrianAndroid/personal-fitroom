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

/// 衣橱内容全部来自 `test-assets/garment-multiview` 的真实单品照，
/// 由 `scripts/prepare-garment-textures.swift` 生成为图集与缩略图。
enum GarmentCatalog {
    /// 仓库化之后的唯一入口：单品来自 `ItemRepository`（内置种子 + 我的录入）。
    /// 只有仓库完全为空（种子文件缺失）时才回落到下面这份历史硬编码清单。
    static var all: [GarmentAsset] {
        let fromRepository = ItemRepository.shared.garments
        return fromRepository.isEmpty ? legacyAll : fromRepository
    }

    /// 历史硬编码清单，仅作兜底
    private static let legacyAll: [GarmentAsset] = [
        // 上衣
        GarmentAsset(
            id: "top_green_hoodie",
            name: "绿连帽衫",
            detail: "平铺实拍 · 正面+背面",
            slot: .top,
            style: .hoodie,
            textureID: "green-hoodie",
            defaultColorID: "sage"
        ),
        GarmentAsset(
            id: "top_gray_tshirt",
            name: "灰色短袖",
            detail: "转台实拍 · 正面+背面",
            slot: .top,
            style: .basicTee,
            textureID: "gray-tshirt",
            defaultColorID: "paper"
        ),
        GarmentAsset(
            id: "top_dark_henley",
            name: "深色长袖",
            detail: "转台实拍 · 正面+背面",
            slot: .top,
            style: .longSleeve,
            textureID: "dark-henley",
            defaultColorID: "black"
        ),
        GarmentAsset(
            id: "top_vest",
            name: "荧光背心",
            detail: "转台实拍 · 无袖",
            slot: .top,
            style: .vest,
            textureID: "vest",
            defaultColorID: "paper"
        ),
        // 外套
        GarmentAsset(
            id: "outer_blue_jacket",
            name: "蓝色夹克",
            detail: "平铺实拍 · 正面+背面",
            slot: .outerwear,
            style: .jacket,
            textureID: "blue-jacket",
            defaultColorID: "denim"
        ),
        GarmentAsset(
            id: "outer_olive_trench",
            name: "橄榄色风衣",
            detail: "平铺实拍 · 正面+背面",
            slot: .outerwear,
            style: .coat,
            textureID: "olive-trench",
            defaultColorID: "clay"
        ),
        // 下装
        GarmentAsset(
            id: "bottom_jeans",
            name: "牛仔裤",
            detail: "实拍 · 正面+背面",
            slot: .bottom,
            style: .straightJeans,
            textureID: "jeans",
            defaultColorID: "denim"
        ),
        GarmentAsset(
            id: "bottom_tan_trousers",
            name: "卡其阔腿裤",
            detail: "平铺实拍 · 正面+背面",
            slot: .bottom,
            style: .straightJeans,
            textureID: "tan-trousers",
            defaultColorID: "paper"
        ),
        GarmentAsset(
            id: "bottom_orange_shorts",
            name: "橙色短裤",
            detail: "平铺实拍 · 正面+背面",
            slot: .bottom,
            style: .shorts,
            textureID: "orange-shorts",
            defaultColorID: "clay"
        ),
        // 鞋
        GarmentAsset(
            id: "shoes_af1",
            name: "白色 AF1",
            detail: "商品实拍 · 斜前+内侧",
            slot: .shoes,
            style: .sneakers,
            textureID: "af1",
            defaultColorID: "paper"
        ),
        GarmentAsset(
            id: "shoes_airmax90",
            name: "深灰 Air Max 90",
            detail: "商品实拍 · 斜前+内侧",
            slot: .shoes,
            style: .sneakers,
            textureID: "airmax90",
            defaultColorID: "black"
        ),
        GarmentAsset(
            id: "shoes_dunk_low",
            name: "黑白 Dunk Low",
            detail: "商品实拍 · 斜前+内侧",
            slot: .shoes,
            style: .sneakers,
            textureID: "dunk-low",
            defaultColorID: "paper"
        ),
        // 包
        GarmentAsset(
            id: "bag_tabby26",
            name: "黑色 Tabby 26",
            detail: "商品实拍 · 正面+背面",
            slot: .bag,
            style: .crossbodyBag,
            textureID: "tabby26",
            defaultColorID: "black"
        ),
        GarmentAsset(
            id: "bag_brooklyn28",
            name: "焦橙 Brooklyn 28",
            detail: "商品实拍 · 正面+背面",
            slot: .bag,
            style: .toteBag,
            textureID: "brooklyn28",
            defaultColorID: "clay"
        ),
        GarmentAsset(
            id: "bag_swing_zip",
            name: "枫糖棕 Swing Zip",
            detail: "商品实拍 · 正面+背面",
            slot: .bag,
            style: .toteBag,
            textureID: "swing-zip",
            defaultColorID: "clay"
        ),
        // 眼镜
        GarmentAsset(
            id: "eyewear_wayfarer",
            name: "Wayfarer 墨镜",
            detail: "商品实拍 · 正面+背面",
            slot: .eyewear,
            style: .sunglasses,
            textureID: "wayfarer",
            defaultColorID: "black"
        ),
        GarmentAsset(
            id: "eyewear_aviator",
            name: "Aviator 墨镜",
            detail: "商品实拍 · 正面+背面",
            slot: .eyewear,
            style: .sunglasses,
            textureID: "aviator",
            defaultColorID: "black"
        ),
        GarmentAsset(
            id: "eyewear_clubmaster",
            name: "Clubmaster 墨镜",
            detail: "商品实拍 · 正面+背面",
            slot: .eyewear,
            style: .sunglasses,
            textureID: "clubmaster",
            defaultColorID: "black"
        )
    ]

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

    static let defaultSelections: [GarmentSlot: GarmentSelection] = [
        .top: GarmentCatalog.asset(id: "top_gray_tshirt")!.selection,
        .bottom: GarmentCatalog.asset(id: "bottom_jeans")!.selection,
        .shoes: GarmentCatalog.asset(id: "shoes_af1")!.selection
    ]
}

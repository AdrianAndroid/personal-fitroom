import Foundation

/// 一条成品记录：一套组合（人像 + 各槽单品）对应一份 8 方位图，图存在 `Results/<记录 id>/`。
///
/// 口径（见 `openspec/changes/results-tab-restore`）：
/// - **一套组合只有一条记录**；想换图点「重新生成」，覆盖这条的 8 张图并更新 `updatedAt`；
/// - 记录里存的是**当时的**人像与单品，后续改衣橱不影响历史；
/// - 不存任何服务端编号；
/// - `isLegacy` 的条目由旧版 `Caches/tryon-v2/` 迁入，只能看/存/删，不能回试穿、也不参与命中。
struct SavedResult: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date
    /// 人像的本机素材 id（`user:<UUID>` / `seed:<name>`）；旧版迁入的为 nil
    var avatarID: String?
    /// 槽位 → 本机素材 id：`top / outerwear / bottom / shoes / bag / eyewear`
    var garments: [String: String]
    /// 组合签名，只作索引；旧版迁入的保留原签名
    var signature: String
    /// 旧版迁入的只读历史成品
    var isLegacy: Bool

    init(
        id: UUID = UUID(),
        title: String,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        avatarID: String?,
        garments: [String: String],
        signature: String,
        isLegacy: Bool = false
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.avatarID = avatarID
        self.garments = garments
        self.signature = signature
        self.isLegacy = isLegacy
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        // 老版本若只存了 createdAt，两者取同一个时间
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        avatarID = try container.decodeIfPresent(String.self, forKey: .avatarID)
        garments = try container.decodeIfPresent([String: String].self, forKey: .garments) ?? [:]
        signature = try container.decode(String.self, forKey: .signature)
        isLegacy = try container.decodeIfPresent(Bool.self, forKey: .isLegacy) ?? false
    }

    /// 标题用的单品名：按「上衣 · 下装 · 鞋 · 包 · 眼镜」顺序拼
    static func title(names: [String]) -> String {
        names.isEmpty ? "未命名搭配" : names.joined(separator: " · ")
    }
}

import Foundation

/// 一套持久保存的试穿成品。
///
/// 服务返回的 8 方位图从临时缓存 `Caches/tryon/` 复制进
/// `Application Support/FitRoom/Results/<id>/`，不会被系统清理；
/// 元数据随 `LocalSnapshot` 落盘。下次打开「成品」Tab 直接显示。
/// `avatarID` / `garmentIDs` 是本机素材 id，只用于「强制更新」重新发请求，不展示。
struct SavedResult: Codable, Identifiable, Equatable {
    let id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date
    var avatarID: String
    var garmentIDs: [String]

    init(
        id: UUID = UUID(),
        title: String,
        avatarID: String,
        garmentIDs: [String],
        createdAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = createdAt
        self.avatarID = avatarID
        self.garmentIDs = garmentIDs
    }
}

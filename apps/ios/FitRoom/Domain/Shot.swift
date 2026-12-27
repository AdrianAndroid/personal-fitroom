import Foundation

/// 一条成片：定稿的 2D 图。
///
/// 图本身随包发布（`Views/<folder>/<方位>.jpg`），这里只记「哪套 + 哪个方位」，
/// 所以成片记录很小、不需要把图再复制一份到沙盒。
struct Shot: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    /// `TryOn2D` 目录名，例如 `bagfit-tabby26-gh`
    var folder: String
    /// 方位文件名，例如 `front`
    var angle: String
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        folder: String,
        angle: String,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.folder = folder
        self.angle = angle
        self.createdAt = createdAt
    }
}

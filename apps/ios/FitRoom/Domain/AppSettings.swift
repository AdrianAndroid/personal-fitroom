import Foundation

/// 本机偏好设置。
///
/// 它单独存在快照的 `settings` 段里，不塞进 `draft`：
/// 否则「清空搭配」会把用户偏好一起清掉。字段全部给默认值并逐项 `decodeIfPresent`，
/// 老的快照文件缺这一段也能直接读，不需要升 schemaVersion。
struct AppSettings: Codable, Equatable {
    /// 选择器是否只列「能直接出图」的单品。App 的核心是任意搭配，所以默认关。
    var onlyCompatibleByDefault: Bool = false
    /// 画布上是否提示「这张图哪部分是替身」
    var showStandInHints: Bool = true
    /// 进试穿页默认停在哪个方位（存 `TryOn2DViewAngle.fileName`，如 `front`）
    var defaultAngleRaw: String = "front"
    /// 当前用于试穿的人像 item id（`seed:avatar_default` 是内置测试人偶）
    var avatarIDRaw: String = "seed:avatar_default"

    static let `default` = AppSettings()

    init() {}

    var defaultAngle: TryOn2DViewAngle {
        TryOn2DViewAngle.allCases.first { $0.fileName == defaultAngleRaw } ?? .front
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = AppSettings()
        onlyCompatibleByDefault = try container.decodeIfPresent(Bool.self, forKey: .onlyCompatibleByDefault)
            ?? fallback.onlyCompatibleByDefault
        showStandInHints = try container.decodeIfPresent(Bool.self, forKey: .showStandInHints)
            ?? fallback.showStandInHints
        defaultAngleRaw = try container.decodeIfPresent(String.self, forKey: .defaultAngleRaw)
            ?? fallback.defaultAngleRaw
        avatarIDRaw = try container.decodeIfPresent(String.self, forKey: .avatarIDRaw)
            ?? fallback.avatarIDRaw
    }
}

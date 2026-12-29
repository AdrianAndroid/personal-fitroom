import Foundation

/// 失败态与失效矩阵的固定文案，集中在这里（见 `openspec/changes/results-tab-restore/design.md`
/// 「失效矩阵」与「成品详情」两节）。
///
/// 为什么集中：这些话既是给用户看的说明，也是 UI 测试按文案断言的锚点。
/// 散在三个视图里改一处漏一处，测试就会跑到假失败；改文案只改这个文件。
enum TryOnFailureText {
    // MARK: - 出图失败态（试穿页画布）

    /// 失败胶囊 / 空态里的按钮
    static let retry = "重试"
    static let copyDiagnostics = "复制诊断"
    static let copiedDiagnostics = "已复制"
    /// 日志还空着时点「复制诊断」的回应，别假装复制成功
    static let noDiagnostics = "还没有诊断日志，先点一次重试"

    // MARK: - 未配置服务

    /// 画布空态提示
    static let serviceMissingCanvas = "还没填试穿服务地址"
    /// 点了按钮却没配地址时的失败说明
    static let serviceMissing = "还没设置试穿服务地址（设置 → 试穿服务）"

    // MARK: - 成品失效矩阵（成品列表 / 详情）

    /// 目录缺图（写入中断 / 被外部清理）
    static let resultIncomplete = "这套图不完整（只存下部分方位）"
    /// 素材被删、目录还在：图能看，但回不了试穿
    static let garmentMissing = "这件单品已不在衣橱，图照旧可看，但回不了试穿"
    /// 目录与素材都没了
    static let resultUnavailable = "这套图已不可用"
    /// 旧版迁移来的记录没有搭配信息
    static let legacyNoGarments = "旧版成品没有保存搭配信息，不能回试穿"
}

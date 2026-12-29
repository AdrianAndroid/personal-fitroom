import Foundation
import Observation

/// 生成中的全屏进度：由 `TryOn2DView` 写入，`RootView` 顶层读取并盖全屏遮罩。
///
/// 时序（见规格 `tryon-generating-ux`）：
/// - 250ms 内完成的请求**不显示**遮罩，避免闪一下；
/// - 遮罩一旦出现，最短停留 400ms；
/// - 遮罩盖住 Tab 栏与顶栏，期间只有「取消」可点。
@MainActor
@Observable
final class GenerationCenter {
    /// 是否有生成在跑（决定遮罩在不在）
    private(set) var isActive = false
    /// 0–1
    private(set) var progress: Double = 0
    /// 组合标题
    private(set) var title: String = ""
    /// 「取消」被按下的次数：试穿页用 `.onChange` 接住，避免闭包捕获旧的状态
    private(set) var cancelRequested: Int = 0

    @ObservationIgnored private var showTask: Task<Void, Never>?
    @ObservationIgnored private var startedAt: Date?
    @ObservationIgnored private var pendingHide = false

    func begin(title: String) {
        self.title = title
        progress = 0.02
        pendingHide = false
        showTask?.cancel()
        startedAt = nil
        showTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard let self, !Task.isCancelled, !self.pendingHide else { return }
            self.startedAt = Date()
            self.isActive = true
        }
    }

    func update(progress value: Double) {
        guard !pendingHide else { return }
        self.progress = max(0.02, min(1, value))
    }

    /// 结束：遮罩若已出现，补足 400ms 最短停留再收
    func end() {
        pendingHide = true
        showTask?.cancel()
        showTask = nil
        guard isActive, let startedAt = self.startedAt else {
            isActive = false
            progress = 0
            return
        }
        let elapsed = Date().timeIntervalSince(startedAt)
        let remaining = max(0, 0.4 - elapsed)
        if remaining == 0 {
            isActive = false
            progress = 0
            return
        }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
            await MainActor.run {
                self?.isActive = false
                self?.progress = 0
            }
        }
    }

    func cancel() {
        cancelRequested &+= 1
    }
}

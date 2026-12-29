import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// 出图诊断日志（P21 / 任务 8.6）
///
/// 只记出图链路上的关键节点：请求开始、进度收尾、成功落盘、失败原因、取消。
/// 落 `Documents/Diagnostics/tryon.log`，滚动保留最后 200 条。
/// 失败胶囊提供「复制诊断」，用户能直接把最近几条发给开发者。
enum TryOnDiagnostics {
    /// 滚动窗口：只留最近 200 条
    static let maxLines = 200
    /// 失败态「复制诊断」带走的条数
    static let copyLineCount = 30

    private static let queue = DispatchQueue(label: "com.personal.fitroom.diagnostics")
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    /// 正式路径：Documents/Diagnostics/tryon.log
    static var fileURL: URL? {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        return docs.appendingPathComponent("Diagnostics/tryon.log")
    }

    /// 写一条；`to:` 只给测试用（不传就是正式路径）
    static func log(_ event: String, to url: URL? = fileURL) {
        guard let url else { return }
        let line = "[\(stamp.string(from: Date()))] \(event)\n"
        queue.sync {
            append(line, to: url)
        }
    }

    /// 最近 N 条（给「复制诊断」用），失败或无文件时返回空串
    static func recent(_ count: Int = copyLineCount, from url: URL? = fileURL) -> String {
        guard let url, let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        return lines.suffix(count).joined(separator: "\n")
    }

    /// 失败态按钮：最近 N 条进剪贴板；返回是否真的放了内容
    @discardableResult
    static func copyToPasteboard() -> Bool {
        let text = recent()
        guard !text.isEmpty else { return false }
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
        return true
    }

    // MARK: - 落盘

    private static func append(_ line: String, to url: URL) {
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        var lines: [String] = []
        if let old = try? String(contentsOf: url, encoding: .utf8) {
            lines = old.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        }
        lines.append(line.trimmingCharacters(in: .newlines))
        if lines.count > maxLines {
            lines = Array(lines.suffix(maxLines))
        }
        let text = lines.joined(separator: "\n") + "\n"
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }
}

import XCTest
import UIKit
@testable import FitRoom

/// 3.1 的实测结论（2026-12-30）：
/// 把客户端 `ImageFingerprint`（CGContext + DeviceGray + 高插值）和服务端
/// `tools/mock-tryon-api/fingerprint.py`（Pillow）对同一张图逐位对照，**距离 121 / 154（满分 256），
/// 两边不是同一套指纹**。原因是灰度转换与缩放插值不同，而服务端自己也有 pil / sips 两条解码路径。
///
/// 生产链路不跨端比指纹（App 只拿它做本地录入查重，服务端靠编号回放），所以不阻塞功能；
/// 这条差异已记进 `openspec/changes/results-tab-restore/verification.md`，任务 3.1 保持未勾。
///
/// 这里留下两条能跑的断言：一条守住「查重真正依赖的属性」——同图重编码后仍然很近；
/// 一条把「两边不一致」钉住，哪天被修一致了会红，提醒回来更新结论。
final class ImageFingerprintStabilityTests: XCTestCase {
    private static let vestFrontHex = "01b8007e0476065e065e027e045e00de00de006e092603970d270ec700ff0130"

    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    /// 同一张图压成 JPEG 0.9 再解开，dHash 必须基本不变（录入查重就是靠这个）
    func testReencodeKeepsFingerprintClose() throws {
        let url = repoRoot.appendingPathComponent("test-assets/garment-multiview/06-vest-360/front.jpg")
        guard let original = UIImage(contentsOfFile: url.path), let data = original.jpegData(compressionQuality: 0.9),
              let reencoded = UIImage(data: data) else {
            throw XCTSkip("仓库里没有 06-vest-360/front.jpg，跳过")
        }
        let distance = ImageFingerprint.make(original).distance(to: ImageFingerprint.make(reencoded))
        XCTAssertLessThanOrEqual(distance, DuplicateFinder.threshold,
                                 "重编码后距离 \(distance) 超过查重阈值（同图必须还能认出来）")
    }

    /// 把「与 python 参考值不一致」钉成一条会跑的断言
    func testKnownDivergenceFromPythonReference() throws {
        let url = repoRoot.appendingPathComponent("test-assets/garment-multiview/06-vest-360/front.jpg")
        guard let image = UIImage(contentsOfFile: url.path) else {
            throw XCTSkip("仓库里没有 06-vest-360/front.jpg，跳过")
        }
        let hex = Self.vestFrontHex
        let hexWords = stride(from: 0, to: hex.count, by: 16).map { start -> UInt64 in
            let s = hex.index(hex.startIndex, offsetBy: start)
            let e = hex.index(s, offsetBy: 16)
            return UInt64(hex[s..<e], radix: 16) ?? 0
        }
        let distance = ImageFingerprint.make(image).distance(to: ImageFingerprint(words: hexWords))
        XCTAssertGreaterThan(distance, 0, "两边突然一致了？请更新 verification.md 与 tasks.md 3.1")
        XCTAssertGreaterThan(distance, DuplicateFinder.threshold,
                             "实测 \(distance)：比查重阈值还差，确认两边不是同一套实现")
    }
}

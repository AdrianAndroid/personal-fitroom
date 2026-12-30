import Foundation
import Photos

/// 仅供自动化测试用：把容器里 `Documents/SeedPhotos/` 的种子图灌进系统相册，
/// 建成「FitRoom 测试」相册，供录入用例在**真实相册面板**里选图。
///
/// 为什么这么绕：产品口径是「App 包里一个素材都不许有、素材只能来自相册」，
/// 而相册里的照片只能由用户（或测试脚本）放进去。所以测试素材的路径是：
/// `test-assets/` → `scripts/seed-photos.sh` 推进容器 → 这里调 PHPhotoLibrary 写进相册；
/// App 包内始终为零素材，正式启动（没有 `-fitroom.seed-photos`）完全不会走这段代码。
enum SeedPhotoInstaller {
    static let albumName = "FitRoom 测试"

    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("-fitroom.seed-photos")
    }

    /// 容器里的种子目录（脚本用 devicectl copy to 推进来）
    static var seedDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SeedPhotos", isDirectory: true)
    }

    static var isInstalled: Bool { PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized }

    static func seedURLs() -> [URL] {
        let allowed: Set<String> = ["jpg", "jpeg", "png", "heic"]
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: seedDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        return urls
            .filter { allowed.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    static func album() -> PHAssetCollection? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", albumName)
        return PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: options).firstObject
    }

    static func albumPhotoCount() -> Int {
        guard let album = album() else { return 0 }
        return PHAsset.fetchAssets(in: album, options: nil).count
    }

    /// 日志同时落盘：真机上没法从 Xcode 控制台读到 App 进程输出，用例跑完直接拉这个文件看结论
    static func writeLog(_ line: String) {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Diagnostics", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("seed.log")
        let stamp = ISO8601DateFormatter().string(from: .now)
        let text = "[\(stamp)] \(line)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(text.utf8))
            try? handle.close()
        } else {
            try? Data(text.utf8).write(to: url)
        }
        NSLog("[Seed] %@", line)
    }

    /// 灌一次就够：相册里已经有同样多的照片就不再重复写（重复灌会让面板里出现一堆同图）
    static func installIfNeeded(log: @escaping (String) -> Void = { writeLog($0) }) {
        guard isEnabled else { return }
        let urls = seedURLs()
        guard !urls.isEmpty else {
            log("容器里没有种子图（先跑 scripts/seed-photos.sh 推到 Documents/SeedPhotos）")
            return
        }

        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            guard status == .authorized || status == .limited else {
                log("相册权限不足 status=\(status.rawValue)，需要在系统弹窗里允许访问")
                return
            }
            let existing = albumPhotoCount()
            if existing >= urls.count {
                log("相册「\(albumName)」已有 \(existing) 张，跳过")
                return
            }

            var createdAlbumID: String?
            PHPhotoLibrary.shared().performChanges {
                if album() == nil {
                    let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: albumName)
                    createdAlbumID = request.placeholderForCreatedAssetCollection.localIdentifier
                }
            } completionHandler: { ok, error in
                if !ok { log("建相册失败：\(error?.localizedDescription ?? "未知")") }

                let collection: PHAssetCollection?
                if let id = createdAlbumID {
                    collection = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
                } else {
                    collection = album()
                }
                guard let collection else {
                    log("拿不到「\(albumName)」相册")
                    return
                }

                var localIDs: [String] = []
                PHPhotoLibrary.shared().performChanges {
                    for url in urls {
                        guard let request = PHAssetCreationRequest.creationRequestForAssetFromImage(atFileURL: url),
                              let placeholder = request.placeholderForCreatedAsset else { continue }
                        localIDs.append(placeholder.localIdentifier)
                    }
                } completionHandler: { ok, error in
                    guard ok else {
                        log("写种子图失败：\(error?.localizedDescription ?? "未知")")
                        return
                    }
                    let assets = PHAsset.fetchAssets(withLocalIdentifiers: localIDs, options: nil)
                    PHPhotoLibrary.shared().performChanges {
                        PHAssetCollectionChangeRequest(for: collection)?.addAssets(assets)
                    } completionHandler: { ok, error in
                        log("灌入 \(assets.count) 张 → 相册「\(albumName)」ok=\(ok) \(error?.localizedDescription ?? "")")
                    }
                }
            }
        }
    }

    /// 一次删掉「FitRoom 测试」相册（连带里面的照片），不碰用户自己的照片
    static func removeAlbum(log: @escaping (String) -> Void = { NSLog("[Seed] %@", $0) }) {
        guard let album = album() else {
            log("没有「\(albumName)」相册，无需清理")
            return
        }
        let count = PHAsset.fetchAssets(in: album, options: nil).count
        PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest.deleteAssetCollections([album] as NSArray)
        } completionHandler: { ok, error in
            log("删除相册「\(albumName)」（\(count) 张）ok=\(ok) \(error?.localizedDescription ?? "")")
        }
    }
}

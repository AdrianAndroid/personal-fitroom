import Foundation
import UIKit

/// 一次生成的结果
struct TryOn2DGeneration {
    /// 本地缓存目录名（由所选人像 + 单品推导，App 不出现服务端编号）
    let signature: String
    /// 服务返回的套编号，只写日志
    let servedCode: String
    let images: [TryOn2DViewAngle: UIImage]
}

enum TryOn2DServiceError: LocalizedError {
    case noBaseURL
    case noAvatar
    case noGarment(String)
    case badResponse(String)
    case server(String)
    case timeout
    case cancelled

    var errorDescription: String? {
        switch self {
        case .noBaseURL: "还没设置服务器地址（设置 → 试穿服务）"
        case .noAvatar: "先在衣橱里录入人像，再生成"
        case .noGarment(let slot): "「\(slot)」还没有单品"
        case .badResponse(let detail): "服务返回看不懂：\(detail)"
        case .server(let message): "服务报错：\(message)"
        case .timeout: "等待超时，服务没在 2 分钟内出图"
        case .cancelled: "已取消"
        }
    }
}

/// 出图客户端。照真实接口走：multipart 建任务 → 轮询 → 拿图片地址 → 下载。
///
/// 请求体只放**真实图片**（人像正面 + 每件单品的正面），不传任何编号；
/// 换真实服务时只需改 `baseURL` 与加鉴权头。
final class TryOn2DService {
    static let shared = TryOn2DService()

    private let session: URLSession
    private var currentTask: URLSessionTask?
    private var cancelled = false

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 180
        config.waitsForConnectivity = true
        session = URLSession(configuration: config)
    }

    // MARK: - 地址

    /// 设置里填的地址，末尾斜杠会被去掉
    static func baseURL(from raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        guard !text.isEmpty, let url = URL(string: text), url.scheme != nil else { return nil }
        return url
    }

    // MARK: - 生成

    /// 上传人像正面 + 各单品正面，等成品；返回已落缓存的 8 方位图。
    func generate(
        avatar: WardrobeItem,
        garments: [WardrobeItem],
        baseURL rawBase: String,
        progress: @escaping (Double) -> Void
    ) async throws -> TryOn2DGeneration {
        guard let base = Self.baseURL(from: rawBase) else { throw TryOn2DServiceError.noBaseURL }
        guard let avatarImage = Self.frontData(for: avatar) else {
            throw TryOn2DServiceError.noAvatar
        }
        var parts: [(name: String, filename: String, data: Data, category: String?)] = [
            ("model_image", "model.jpg", avatarImage, nil)
        ]
        let categories = ["top", "bottom", "shoes", "bag", "eyewear"]
        for (index, item) in garments.enumerated() {
            guard let data = Self.frontData(for: item) else {
                throw TryOn2DServiceError.noGarment(item.name)
            }
            let field = index == 0 ? "garment_image" : "garment_image_\(index + 1)"
            let category = item.slot.map { Self.categoryName($0) } ?? categories[min(index, categories.count - 1)]
            parts.append((field, "garment\(index + 1).jpg", data, category))
        }

        cancelled = false
        let boundary = "fitroom-\(UUID().uuidString)"
        var body = Data()
        for part in parts {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(part.name)\"; filename=\"\(part.filename)\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
            body.append(part.data)
            body.append("\r\n".data(using: .utf8)!)
        }
        func field(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append((value + "\r\n").data(using: .utf8)!)
        }
        field("views", "8")
        field("category", parts.compactMap(\.category).joined(separator: ","))
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        var request = URLRequest(url: base.appendingPathComponent("v1/tryon/jobs"))
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body

        progress(0.05)
        let (data, response) = try await send(request)
        guard let http = response as? HTTPURLResponse else { throw TryOn2DServiceError.badResponse("没有状态码") }
        guard (200..<300).contains(http.statusCode) else {
            throw TryOn2DServiceError.server(Self.message(from: data, status: http.statusCode))
        }
        guard let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let jobID = payload["id"] as? String else {
            throw TryOn2DServiceError.badResponse("建任务没返回 id")
        }

        // 轮询
        let deadline = Date().addingTimeInterval(120)
        var result: [String: Any]?
        while Date() < deadline {
            if cancelled { throw TryOn2DServiceError.cancelled }
            try await Task.sleep(nanoseconds: 600_000_000)
            let (pollData, pollResponse) = try await send(URLRequest(url: base.appendingPathComponent("v1/tryon/jobs/\(jobID)")))
            guard let pollHTTP = pollResponse as? HTTPURLResponse, (200..<300).contains(pollHTTP.statusCode),
                  let poll = try? JSONSerialization.jsonObject(with: pollData) as? [String: Any] else {
                continue
            }
            switch poll["status"] as? String {
            case "processing":
                let raw = (poll["progress"] as? Double) ?? 0
                progress(0.05 + min(0.7, raw / 100 * 0.7))
            case "succeeded":
                result = poll
            case "failed":
                throw TryOn2DServiceError.server((poll["error"] as? String) ?? "生成失败")
            case "cancelled":
                throw TryOn2DServiceError.cancelled
            default:
                break
            }
            if result != nil { break }
        }
        guard let result,
              let body = result["result"] as? [String: Any],
              let code = body["code"] as? String,
              let list = body["images"] as? [[String: Any]] else {
            throw TryOn2DServiceError.timeout
        }

        // 8 张并行下载 → 落缓存
        var images: [TryOn2DViewAngle: UIImage] = [:]
        var signature = ""
        try await withThrowingTaskGroup(of: (TryOn2DViewAngle, UIImage)?.self) { group in
            for entry in list {
                guard let angleRaw = entry["angle"] as? String,
                      let urlString = entry["url"] as? String,
                      let angle = TryOn2DViewAngle.allCases.first(where: { $0.fileName == angleRaw }),
                      let url = URL(string: urlString) else { continue }
                group.addTask { [session] in
                    let (imgData, _) = try await session.data(from: url)
                    return UIImage(data: imgData).map { (angle, $0) }
                }
            }
            for try await pair in group {
                if let (angle, image) = pair { images[angle] = image }
            }
        }
        guard !images.isEmpty else { throw TryOn2DServiceError.badResponse("没拿到任何图") }

        // 目录名由本地选择推导，不使用服务端编号。
        // 上装维度把外套算进来：选外套时 topID 存的是外套条目，画布解析也用这个 id，
        // 两边必须一致，否则出完的图下次进页面读不到缓存。
        signature = TryOn2DCache.signature(
            avatar: avatar.id,
            top: garments.first(where: { $0.slot == .top || $0.slot == .outerwear })?.id ?? "-",
            bottom: garments.first(where: { $0.slot == .bottom })?.id ?? "-",
            shoes: garments.first(where: { $0.slot == .shoes })?.id ?? "-",
            bag: garments.first(where: { $0.slot == .bag })?.id,
            eyewear: garments.first(where: { $0.slot == .eyewear })?.id
        )
        for (angle, image) in images {
            if let data = image.jpegData(compressionQuality: 0.92) {
                TryOn2DCache.store(signature, angle: angle, data: data)
            }
        }
        progress(1.0)
        print("[FitRoom] 生成完成，服务套编号 \(code) → 缓存 \(signature)")
        return TryOn2DGeneration(signature: signature, servedCode: code, images: images)
    }

    func cancel() {
        cancelled = true
        currentTask?.cancel()
    }

    // MARK: - 内部

    private func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch let error as URLError {
            throw TryOn2DServiceError.badResponse("\(error.localizedDescription)（检查服务器地址与同一 WiFi）")
        }
    }

    private static func message(from data: Data, status: Int) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let message = obj["message"] as? String { return "\(status) \(message)" }
            if let error = obj["error"] as? String { return "\(status) \(error)" }
        }
        return "HTTP \(status)"
    }

    /// 单品/人像的正面图。缺正面就退到最接近的方位。
    private static func frontData(for item: WardrobeItem) -> Data? {
        guard let hit = ItemRepository.shared.imageURL(for: item, angle: .front) else {
            // 极简图（只有一张）也要能传
            if let view = item.views.values.first,
               let url = ItemRepository.shared.imageURL(for: item, relativePath: view.path),
               let data = try? Data(contentsOf: url),
               let image = UIImage(data: data) {
                return image.jpegData(compressionQuality: 0.9)
            }
            return nil
        }
        guard let image = UIImage(contentsOfFile: hit.url.path) else { return nil }
        return image.jpegData(compressionQuality: 0.9)
    }

    private static func categoryName(_ slot: GarmentSlot) -> String {
        switch slot {
        case .top, .outerwear: "top"
        case .bottom: "bottom"
        case .shoes: "shoes"
        case .bag: "bag"
        case .eyewear: "eyewear"
        }
    }
}

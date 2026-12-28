import Foundation

enum LocalStoreError: Error, Equatable, LocalizedError {
    case unsupportedSchema(Int)
    case invalidData

    var errorDescription: String? {
        switch self {
        case .unsupportedSchema(let version):
            return "本地数据版本 \(version) 不受当前 App 支持。"
        case .invalidData:
            return "本地数据无法读取。"
        }
    }
}

protocol FitRoomPersisting {
    func load() throws -> LocalSnapshot?
    func save(_ snapshot: LocalSnapshot) throws
}

struct JSONLocalStore: FitRoomPersisting {
    let fileURL: URL

    init(directory: URL? = nil, filename: String = "fitroom-local-state.json") {
        let base: URL
        if let directory {
            base = directory
        } else {
            let applicationSupport = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            )[0]
            base = applicationSupport.appendingPathComponent("FitRoom", isDirectory: true)
        }
        fileURL = base.appendingPathComponent(filename)
    }

    func load() throws -> LocalSnapshot? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(LocalSnapshot.self, from: data)
        } catch let error as LocalStoreError {
            backupBrokenFile()
            throw error
        } catch let error as AvatarValidationError {
            backupBrokenFile()
            throw error
        } catch {
            backupBrokenFile()
            throw LocalStoreError.invalidData
        }
    }

    /// 读不回来时先留一份证据：否则下一次自动保存会把用户的旧数据直接覆盖掉
    private func backupBrokenFile() {
        let stamp = Int(Date().timeIntervalSince1970)
        let backup = fileURL.appendingPathExtension("bak-\(stamp)")
        try? FileManager.default.copyItem(at: fileURL, to: backup)
    }

    func save(_ snapshot: LocalSnapshot) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snapshot)
        try data.write(to: fileURL, options: [.atomic])
    }
}

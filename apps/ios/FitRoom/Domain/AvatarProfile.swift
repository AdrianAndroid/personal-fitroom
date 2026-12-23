import Foundation

struct AvatarProfile: Codable, Equatable {
    static let supportedSchemaVersion = 1
    static let `default` = AvatarProfile()

    var schemaVersion: Int
    var heightCm: Double
    var weightKg: Double
    var waist: Double
    var shoulder: Double

    init(
        heightCm: Double = 170,
        weightKg: Double = 65,
        waist: Double = 0,
        shoulder: Double = 0
    ) {
        self.schemaVersion = Self.supportedSchemaVersion
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.waist = waist
        self.shoulder = shoulder
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        guard schemaVersion == Self.supportedSchemaVersion else {
            throw AvatarValidationError.unsupportedSchema(schemaVersion)
        }
        heightCm = try container.decode(Double.self, forKey: .heightCm)
        weightKg = try container.decode(Double.self, forKey: .weightKg)
        waist = try container.decode(Double.self, forKey: .waist)
        shoulder = try container.decode(Double.self, forKey: .shoulder)
        try validate()
    }

    func validated() throws -> AvatarProfile {
        try validate()
        return self
    }

    func validate() throws {
        guard heightCm.isFinite, (140...210).contains(heightCm) else {
            throw AvatarValidationError.invalidHeight
        }
        guard weightKg.isFinite, (40...200).contains(weightKg) else {
            throw AvatarValidationError.invalidWeight
        }
        guard waist.isFinite, (-1...1).contains(waist) else {
            throw AvatarValidationError.invalidWaist
        }
        guard shoulder.isFinite, (-1...1).contains(shoulder) else {
            throw AvatarValidationError.invalidShoulder
        }
    }
}

enum AvatarValidationError: Error, Equatable, LocalizedError {
    case invalidHeight
    case invalidWeight
    case invalidWaist
    case invalidShoulder
    case unsupportedSchema(Int)

    var errorDescription: String? {
        switch self {
        case .invalidHeight:
            return "身高需在 140–210 cm 之间。"
        case .invalidWeight:
            return "体重需在 40–200 kg 之间。"
        case .invalidWaist:
            return "腰身调整需在 -1 到 1 之间。"
        case .invalidShoulder:
            return "肩宽调整需在 -1 到 1 之间。"
        case .unsupportedSchema(let version):
            return "不支持的人偶档案版本：\(version)。"
        }
    }
}

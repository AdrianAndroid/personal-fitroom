import Foundation
import UIKit

/// 一个已生成的 2D 试穿透组合：上衣 + 下装 + 鞋 → 一张图
struct TryOn2DCombo: Codable, Hashable {
    let top: String
    let bottom: String
    let shoes: String
    let image: String

    static func key(top: String, bottom: String, shoes: String) -> String {
        "\(top)|\(bottom)|\(shoes)"
    }

    var key: String { Self.key(top: top, bottom: bottom, shoes: shoes) }
}

/// 2D 试穿可切换的三个类别（外套/包/眼镜暂未纳入矩阵）
enum TryOn2DSlot: String, CaseIterable, Identifiable {
    case top
    case bottom
    case shoes

    var id: String { rawValue }

    var garmentSlot: GarmentSlot {
        switch self {
        case .top: .top
        case .bottom: .bottom
        case .shoes: .shoes
        }
    }

    var title: String { garmentSlot.displayName }
    var symbolName: String { garmentSlot.symbolName }
}

@MainActor
enum TryOn2DLibrary {
    private static var loaded = false
    private static var combosByKey: [String: TryOn2DCombo] = [:]
    private static var optionsBySlot: [TryOn2DSlot: [GarmentAsset]] = [:]
    private static var images: [String: UIImage] = [:]

    static var isEmpty: Bool { allCombos.isEmpty }

    static var allCombos: [TryOn2DCombo] {
        ensureLoaded()
        return Array(combosByKey.values).sorted { $0.image < $1.image }
    }

    static func options(for slot: TryOn2DSlot) -> [GarmentAsset] {
        ensureLoaded()
        return optionsBySlot[slot] ?? []
    }

    static func combo(top: String, bottom: String, shoes: String) -> TryOn2DCombo? {
        ensureLoaded()
        return combosByKey[TryOn2DCombo.key(top: top, bottom: bottom, shoes: shoes)]
    }

    static func image(for combo: TryOn2DCombo) -> UIImage? {
        if let hit = images[combo.image] { return hit }
        guard let url = Bundle.main.url(forResource: combo.image, withExtension: nil),
              let image = UIImage(contentsOfFile: url.path) else {
            print("[FitRoom] 缺少 2D 组合图 \(combo.image)")
            return nil
        }
        images[combo.image] = image
        return image
    }

    private static func ensureLoaded() {
        guard !loaded else { return }
        loaded = true
        guard let url = Bundle.main.url(forResource: "combos", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            print("[FitRoom] 缺少 2D 组合清单 combos.json")
            return
        }
        do {
            let payload = try JSONDecoder().decode(Payload.self, from: data)
            for combo in payload.items {
                combosByKey[combo.key] = combo
            }
            // 选项顺序按清单里的 slots 顺序，再映射成 GarmentAsset
            optionsBySlot[.top] = payload.slots.top.compactMap { GarmentCatalog.asset(id: $0) }
            optionsBySlot[.bottom] = payload.slots.bottom.compactMap { GarmentCatalog.asset(id: $0) }
            optionsBySlot[.shoes] = payload.slots.shoes.compactMap { GarmentCatalog.asset(id: $0) }
        } catch {
            print("[FitRoom] 2D 组合清单解析失败：\(error)")
        }
    }

    private struct Payload: Decodable {
        struct Slots: Decodable {
            let top: [String]
            let bottom: [String]
            let shoes: [String]
        }

        let slots: Slots
        let items: [TryOn2DCombo]
    }
}

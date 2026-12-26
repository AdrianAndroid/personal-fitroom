import Foundation
import RealityKit
import UIKit

enum AvatarFactory {
    static func makeFigure(
        profile: AvatarProfile,
        selections: [GarmentSlot: GarmentSelection]
    ) -> Entity {
        let root = Entity()
        root.name = "fitroom.figure"

        let heightScale = Float(profile.heightCm / 175.0)
        root.scale = [heightScale, heightScale, heightScale]

        let weightNorm = Float((profile.weightKg - 40) / 160 * 2 - 1)
        let waist = Float(profile.waist)
        let shoulder = Float(profile.shoulder)
        let bulk = Float(1 + 0.17 * weightNorm + 0.08 * waist)
        let shoulderWidth = Float(1 + 0.10 * shoulder + 0.05 * weightNorm)
        let lowerWidth = Float(1 + 0.15 * weightNorm + 0.07 * waist)

        root.addChild(makeBody(bulk: bulk, shoulderWidth: shoulderWidth, lowerWidth: lowerWidth))

        for slot in GarmentSlot.allCases {
            guard let selection = selections[slot],
                  let asset = GarmentCatalog.asset(id: selection.assetID) else { continue }
            let color = GarmentColor.find(selection.colorID)
            let garment = makeGarment(
                asset: asset,
                color: UIColor(hex: color.hex),
                bulk: bulk,
                shoulderWidth: shoulderWidth,
                lowerWidth: lowerWidth
            )
            root.addChild(garment)
        }
        return root
    }

    private static func makeBody(
        bulk: Float,
        shoulderWidth: Float,
        lowerWidth: Float
    ) -> Entity {
        let body = Entity()
        body.name = "body"
        let skin = UIColor(hex: "#C9B7A4")

        for side in [-1.0 as Float, 1.0 as Float] {
            body.addChild(box(
                name: "leg",
                size: [0.16, 0.74, 0.19],
                position: [side * 0.105 * lowerWidth, 0.47, 0],
                color: skin,
                cornerRadius: 0.065,
                scaleX: lowerWidth
            ))
            body.addChild(box(
                name: "upperArm",
                size: [0.105, 0.55, 0.115],
                position: [side * 0.275 * shoulderWidth, 1.17, 0],
                color: skin,
                cornerRadius: 0.05,
                rotationZ: -side * 0.07
            ))
            body.addChild(sphere(
                name: "hand",
                radius: 0.057,
                position: [side * 0.295 * shoulderWidth, 0.875, 0.005],
                color: skin,
                scale: [0.85, 1.12, 0.85]
            ))
        }

        body.addChild(box(
            name: "pelvis",
            size: [0.36, 0.22, 0.22],
            position: [0, 0.88, 0],
            color: skin,
            cornerRadius: 0.075,
            scaleX: lowerWidth
        ))
        body.addChild(box(
            name: "torso",
            size: [0.42, 0.54, 0.23],
            position: [0, 1.20, 0],
            color: skin,
            cornerRadius: 0.09,
            scaleX: bulk * shoulderWidth
        ))
        body.addChild(cylinder(
            name: "neck",
            radius: 0.052,
            height: 0.10,
            position: [0, 1.515, 0],
            color: skin
        ))
        body.addChild(sphere(
            name: "head",
            radius: 0.108,
            position: [0, 1.635, 0.008],
            color: skin,
            scale: [0.91, 1.08, 0.96]
        ))
        return body
    }

    private static func makeGarment(
        asset: GarmentAsset,
        color: UIColor,
        bulk: Float,
        shoulderWidth: Float,
        lowerWidth: Float
    ) -> Entity {
        let group = Entity()
        group.name = "garment.\(asset.id)"

        switch asset.style {
        case .basicTee, .hoodie:
            let isHoodie = asset.style == .hoodie
            let width = bulk * shoulderWidth
            let torsoHeight: Float = isHoodie ? 0.60 : 0.54
            let torsoY: Float = isHoodie ? 1.18 : 1.21
            group.addChild(box(
                name: "topBody",
                size: [isHoodie ? 0.48 : 0.46, torsoHeight, isHoodie ? 0.285 : 0.265],
                position: [0, torsoY, 0],
                color: color,
                cornerRadius: isHoodie ? 0.105 : 0.085,
                scaleX: width,
                scaleZ: bulk
            ))

            for side in [-1.0 as Float, 1.0 as Float] {
                let sleeveHeight: Float = isHoodie ? 0.57 : 0.25
                let sleeveY: Float = isHoodie ? 1.16 : 1.34
                group.addChild(box(
                    name: "sleeve",
                    size: [isHoodie ? 0.135 : 0.145, sleeveHeight, isHoodie ? 0.16 : 0.17],
                    position: [side * (isHoodie ? 0.285 : 0.275) * shoulderWidth, sleeveY, 0],
                    color: color,
                    cornerRadius: 0.055,
                    rotationZ: -side * 0.08
                ))
            }

            if isHoodie {
                group.addChild(box(
                    name: "pocket",
                    size: [0.25, 0.14, 0.025],
                    position: [0, 1.045, 0.148 * bulk],
                    color: color,
                    cornerRadius: 0.025
                ))
            }

        case .straightJeans, .shorts:
            let isLong = asset.style == .straightJeans
            group.addChild(box(
                name: "waistband",
                size: [0.39, 0.21, 0.25],
                position: [0, 0.90, 0],
                color: color,
                cornerRadius: 0.065,
                scaleX: lowerWidth,
                scaleZ: lowerWidth
            ))
            for side in [-1.0 as Float, 1.0 as Float] {
                group.addChild(box(
                    name: "pantsLeg",
                    size: [0.185, isLong ? 0.74 : 0.33, 0.215],
                    position: [
                        side * 0.105 * lowerWidth,
                        isLong ? 0.48 : 0.705,
                        0
                    ],
                    color: color,
                    cornerRadius: 0.065,
                    scaleX: lowerWidth
                ))
            }

        case .sneakers, .boots:
            let isBoot = asset.style == .boots
            let soleColor = UIColor(hex: "#E5E1D8")
            for side in [-1.0 as Float, 1.0 as Float] {
                let x = side * 0.105 * lowerWidth
                group.addChild(box(
                    name: "sole",
                    size: [0.19, 0.035, 0.31],
                    position: [x, 0.025, 0.035],
                    color: soleColor,
                    cornerRadius: 0.018
                ))
                group.addChild(box(
                    name: "shoeUpper",
                    size: [0.18, isBoot ? 0.20 : 0.115, isBoot ? 0.215 : 0.285],
                    position: [x, isBoot ? 0.14 : 0.085, isBoot ? 0.005 : 0.045],
                    color: color,
                    cornerRadius: 0.055
                ))
            }
        case .jacket, .coat:
            let isCoat = asset.style == .coat
            let width = bulk * shoulderWidth
            group.addChild(box(
                name: "outerBody",
                size: [isCoat ? 0.54 : 0.52, isCoat ? 0.74 : 0.58, isCoat ? 0.31 : 0.30],
                position: [0, isCoat ? 1.10 : 1.17, 0],
                color: color,
                cornerRadius: 0.095,
                scaleX: width,
                scaleZ: bulk
            ))
            for side in [-1.0 as Float, 1.0 as Float] {
                group.addChild(box(
                    name: "outerSleeve",
                    size: [0.155, isCoat ? 0.66 : 0.58, isCoat ? 0.18 : 0.17],
                    position: [side * (isCoat ? 0.30 : 0.29) * shoulderWidth, isCoat ? 1.09 : 1.15, 0],
                    color: color,
                    cornerRadius: 0.06,
                    rotationZ: -side * 0.07
                ))
            }
            group.addChild(box(
                name: "collar",
                size: [0.30, 0.07, 0.17],
                position: [0, isCoat ? 1.47 : 1.45, 0.01],
                color: color,
                cornerRadius: 0.03
            ))

        case .skirt:
            group.addChild(box(
                name: "skirtWaist",
                size: [0.40, 0.16, 0.27],
                position: [0, 0.93, 0],
                color: color,
                cornerRadius: 0.055,
                scaleX: lowerWidth,
                scaleZ: lowerWidth
            ))
            group.addChild(box(
                name: "skirtHem",
                size: [0.50, 0.34, 0.33],
                position: [0, 0.70, 0],
                color: color,
                cornerRadius: 0.07,
                scaleX: lowerWidth,
                scaleZ: lowerWidth
            ))

        case .crossbodyBag:
            group.addChild(box(
                name: "strap",
                size: [0.035, 0.66, 0.022],
                position: [0.02, 1.16, 0.145 * bulk],
                color: color,
                cornerRadius: 0.008,
                rotationZ: 0.42
            ))
            group.addChild(box(
                name: "bagBody",
                size: [0.19, 0.16, 0.075],
                position: [0.175, 0.93, 0.135 * bulk],
                color: color,
                cornerRadius: 0.022
            ))

        case .toteBag:
            group.addChild(box(
                name: "toteBody",
                size: [0.22, 0.26, 0.09],
                position: [0.275, 0.80, 0.05],
                color: color,
                cornerRadius: 0.022
            ))
            for side in [-1.0 as Float, 1.0 as Float] {
                group.addChild(box(
                    name: "toteHandle",
                    size: [0.016, 0.12, 0.016],
                    position: [0.275 + side * 0.06, 0.975, 0.05],
                    color: color,
                    cornerRadius: 0.007
                ))
            }

        case .sunglasses:
            let lensColor = UIColor(hex: "#1B1D20")
            for side in [-1.0 as Float, 1.0 as Float] {
                group.addChild(box(
                    name: "lens",
                    size: [0.072, 0.034, 0.014],
                    position: [side * 0.048, 1.648, 0.098],
                    color: lensColor,
                    cornerRadius: 0.012
                ))
                group.addChild(box(
                    name: "temple",
                    size: [0.008, 0.008, 0.075],
                    position: [side * 0.088, 1.648, 0.055],
                    color: lensColor,
                    cornerRadius: 0.003
                ))
            }
            group.addChild(box(
                name: "bridge",
                size: [0.03, 0.008, 0.01],
                position: [0, 1.648, 0.098],
                color: lensColor,
                cornerRadius: 0.004
            ))

        case .cap:
            group.addChild(sphere(
                name: "capDome",
                radius: 0.112,
                position: [0, 1.690, 0],
                color: color,
                scale: [1.02, 0.60, 1.02]
            ))
            group.addChild(box(
                name: "capBrim",
                size: [0.19, 0.014, 0.095],
                position: [0, 1.700, 0.105],
                color: color,
                cornerRadius: 0.005
            ))
        }
        return group
    }

    private static func box(
        name: String,
        size: SIMD3<Float>,
        position: SIMD3<Float>,
        color: UIColor,
        cornerRadius: Float,
        scaleX: Float = 1,
        scaleZ: Float = 1,
        rotationZ: Float = 0
    ) -> ModelEntity {
        let mesh = MeshResource.generateBox(
            width: size.x,
            height: size.y,
            depth: size.z,
            cornerRadius: cornerRadius
        )
        var material = SimpleMaterial(color: color, roughness: 0.82, isMetallic: false)
        material.roughness = 0.82
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.name = name
        entity.position = position
        entity.scale = [scaleX, 1, scaleZ]
        if rotationZ != 0 {
            entity.orientation = simd_quatf(angle: rotationZ, axis: [0, 0, 1])
        }
        return entity
    }

    private static func sphere(
        name: String,
        radius: Float,
        position: SIMD3<Float>,
        color: UIColor,
        scale: SIMD3<Float>
    ) -> ModelEntity {
        let mesh = MeshResource.generateSphere(radius: radius)
        let material = SimpleMaterial(color: color, roughness: 0.82, isMetallic: false)
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.name = name
        entity.position = position
        entity.scale = scale
        return entity
    }

    private static func cylinder(
        name: String,
        radius: Float,
        height: Float,
        position: SIMD3<Float>,
        color: UIColor
    ) -> ModelEntity {
        let mesh = MeshResource.generateCylinder(height: height, radius: radius)
        let material = SimpleMaterial(color: color, roughness: 0.82, isMetallic: false)
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.name = name
        entity.position = position
        return entity
    }
}

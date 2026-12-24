import SwiftUI
import RealityKit
import UIKit

struct FigureSignature: Equatable {
    let profile: AvatarProfile
    let selections: [GarmentSlot: GarmentSelection]
}

@MainActor
final class StudioSceneController {
    fileprivate weak var arView: ARView?

    func snapshot() async -> UIImage? {
        guard let arView else { return nil }
        let image = await withCheckedContinuation { continuation in
            arView.snapshot(saveToHDR: false) { image in
                continuation.resume(returning: image)
            }
        }
        return image?.addingFitRoomWatermark()
    }
}

struct StudioSceneView: UIViewRepresentable {
    let profile: AvatarProfile
    let selections: [GarmentSlot: GarmentSelection]
    let camera: CameraState
    let controller: StudioSceneController

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        arView.environment.background = .color(UIColor(hex: "#F2EFE8"))
        arView.isUserInteractionEnabled = false
        controller.arView = arView
        context.coordinator.setup(arView: arView)
        return arView
    }

    func updateUIView(_ arView: ARView, context: Context) {
        context.coordinator.update(
            profile: profile,
            selections: selections,
            camera: camera
        )
    }

    static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
        coordinator.tearDown()
    }

    @MainActor
    final class Coordinator {
        private weak var arView: ARView?
        private var anchor: AnchorEntity?
        private var figureRoot: Entity?
        private var cameraEntity: PerspectiveCamera?
        private var lastSignature: FigureSignature?
        private var lastProfile: AvatarProfile?
        private var lastSelections: [GarmentSlot: GarmentSelection] = [:]
        private var lastCamera: CameraState?
        private var isPreparingRealisticAvatar = false

        func setup(arView: ARView) {
            self.arView = arView
            let anchor = AnchorEntity(world: .zero)
            arView.scene.addAnchor(anchor)
            self.anchor = anchor

            let figureRoot = Entity()
            figureRoot.name = "figureRoot"
            anchor.addChild(figureRoot)
            self.figureRoot = figureRoot

            let camera = PerspectiveCamera()
            camera.name = "studioCamera"
            anchor.addChild(camera)
            self.cameraEntity = camera

            let platform = ModelEntity(
                mesh: .generateCylinder(height: 0.035, radius: 0.76),
                materials: [SimpleMaterial(color: UIColor(hex: "#E4DED3"), roughness: 0.95, isMetallic: false)]
            )
            platform.position = [0, -0.025, 0]
            anchor.addChild(platform)

            let keyLight = DirectionalLight()
            keyLight.light.intensity = 1600
            keyLight.light.color = UIColor(hex: "#FFF7EA")
            keyLight.position = [2.4, 3.6, 3.0]
            keyLight.look(at: [0, 0.9, 0], from: keyLight.position, relativeTo: nil)
            anchor.addChild(keyLight)

            let fillLight = DirectionalLight()
            fillLight.light.intensity = 700
            fillLight.light.color = UIColor(hex: "#E8F0FF")
            fillLight.position = [-2.5, 2.0, 2.0]
            fillLight.look(at: [0, 1.0, 0], from: fillLight.position, relativeTo: nil)
            anchor.addChild(fillLight)

            let rimLight = DirectionalLight()
            rimLight.light.intensity = 900
            rimLight.position = [0, 2.4, -3.0]
            rimLight.look(at: [0, 1.0, 0], from: rimLight.position, relativeTo: nil)
            anchor.addChild(rimLight)

            Task { [weak self] in
                await self?.prepareRealisticAvatar()
            }
        }

        /// 异步加载写实人像；加载完成后强制重建一次 figure。
        private func prepareRealisticAvatar() async {
            guard !isPreparingRealisticAvatar else { return }
            isPreparingRealisticAvatar = true
            defer { isPreparingRealisticAvatar = false }

            let avatar = await RealisticAvatarStore.loadIfNeeded()
            guard avatar != nil else { return }

            lastSignature = nil
            if let profile = lastProfile, let camera = lastCamera {
                update(profile: profile, selections: lastSelections, camera: camera)
            }
        }

        func update(
            profile: AvatarProfile,
            selections: [GarmentSlot: GarmentSelection],
            camera: CameraState
        ) {
            lastProfile = profile
            lastSelections = selections
            lastCamera = camera

            let signature = FigureSignature(profile: profile, selections: selections)
            if signature != lastSignature {
                figureRoot?.children.removeAll()

                if let avatar = RealisticAvatarStore.entity {
                    // 写实人像：按用户身高等比缩放，脚底保持在地面
                    let scaled = avatar.clone(recursive: true)
                    let heightScale = Float(profile.heightCm / 172.0)
                    scaled.scale = SIMD3<Float>(repeating: heightScale)
                    scaled.name = "realisticAvatar"

                    // 写真模型自带衣物，这里在外面套一层可替换的衣物壳
                    let clothing = RealisticAvatarStore.makeClothing(selections: selections)
                    scaled.addChild(clothing)

                    figureRoot?.addChild(scaled)
                } else {
                    let figure = AvatarFactory.makeFigure(profile: profile, selections: selections)
                    figureRoot?.addChild(figure)
                }

                lastSignature = signature
            }

            let heightScale = Float(profile.heightCm / 175.0)
            let target = SIMD3<Float>(0, 0.92 * heightScale, 0)
            let distance = Float(camera.distance) * heightScale
            let yaw = Float(camera.yaw)
            let pitch = Float(camera.pitch)
            let horizontalDistance = distance * cos(pitch)
            let position = SIMD3<Float>(
                sin(yaw) * horizontalDistance,
                target.y + sin(pitch) * distance,
                cos(yaw) * horizontalDistance
            )
            cameraEntity?.look(at: target, from: position, relativeTo: nil)
        }

        func tearDown() {
            anchor?.removeFromParent()
            anchor = nil
            figureRoot = nil
            cameraEntity = nil
            lastSignature = nil
        }
    }
}

private extension UIImage {
    func addingFitRoomWatermark() -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))

            let text = "FitRoom · 3D 搭配" as NSString
            let fontSize = max(18, size.width * 0.032)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize, weight: .medium),
                .foregroundColor: UIColor(white: 0.25, alpha: 0.72)
            ]
            let textSize = text.size(withAttributes: attributes)
            let origin = CGPoint(
                x: (size.width - textSize.width) / 2,
                y: size.height - textSize.height - size.height * 0.035
            )
            text.draw(at: origin, withAttributes: attributes)
        }
    }
}

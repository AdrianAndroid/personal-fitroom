import Foundation
import RealityKit
import UIKit

/// 缓存从混元 3D Studio 导出的写实人像（usdz）。
///
/// 模型体积大（约 140 MB、200 万面），只在首次渲染时异步加载一次并复用，
/// 加载失败时调用方回退到 `AvatarFactory` 的程序化人偶。
@MainActor
enum RealisticAvatarStore {
    /// Bundle 内的资源名（对应 Resources/Avatar/hunyuan-v36-2m.usdz）
    static let resourceName = "hunyuan-v36-2m"

    /// 模型可用性结论，供界面按需提示
    enum Availability: Equatable {
        case unknown
        case loaded
        case missing(searched: [String])
        case failed(String)
        /// 模拟器软渲染 200 万面会触发 Metal XPC 崩溃，主动跳过
        case skippedOnSimulator
    }

    private static var cached: Entity?
    private static var isLoading = false
    private static var didFail = false

    private(set) static var availability: Availability = .unknown

    /// 已加载的模型（归一化后：脚底在 y=0、朝向 +Z、身高 1.72m）
    static var entity: Entity? { cached }

    static var isUnavailable: Bool { didFail }

    @discardableResult
    static func loadIfNeeded() async -> Entity? {
        if let cached { return cached }
        if isLoading { return nil }

        isLoading = true
        defer { isLoading = false }

        #if targetEnvironment(simulator)
        // 142 MB / 200 万面的写真模型在模拟器软渲染下会 Metal XPC 崩溃，
        // 这里直接跳过并回退程序化人偶，真机路径保持不变。
        didFail = true
        availability = .skippedOnSimulator
        print("[FitRoom] 模拟器跳过写真模型加载，使用程序化人偶")
        return nil
        #else
        let searched = candidateURLs()
        guard let url = searched.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            didFail = true
            availability = .missing(searched: searched.map(\.path))
            print("[FitRoom] 写真模型缺失，已回退程序化人偶")
            print("[FitRoom] 获取方式：在仓库根目录执行 ./scripts/fetch-assets.sh")
            for path in searched.map(\.path) {
                print("[FitRoom]   查找过 \(path)")
            }
            return nil
        }

        // 模型较大，放到后台队列解析，避免阻塞主线程
        let loaded: Entity? = await Task.detached(priority: .userInitiated) { () -> Entity? in
            try? await Entity(contentsOf: url)
        }.value

        guard let root = loaded else {
            didFail = true
            availability = .failed(url.lastPathComponent)
            print("[FitRoom] 写真模型解析失败：\(url.path)")
            return nil
        }

        let normalized = normalize(root, targetHeight: 1.72)
        cached = normalized
        availability = .loaded
        return normalized
        #endif
    }

    /// 依次尝试：App Bundle → Application Support/Avatar（留给后续运行时下载）
    private static func candidateURLs() -> [URL] {
        var urls: [URL] = []
        if let bundled = Bundle.main.url(forResource: resourceName, withExtension: "usdz") {
            urls.append(bundled)
        }
        urls.append(applicationSupportURL())
        return urls
    }

    /// 运行时下载的落点，未来「首启下载资产」直接写到这里即可被加载
    static func applicationSupportURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        return base
            .appendingPathComponent("Avatar", isDirectory: true)
            .appendingPathComponent("\(resourceName).usdz")
    }

    /// 把模型缩放到目标身高，脚底落到 y=0，水平居中。
    private static func normalize(_ entity: Entity, targetHeight: Float) -> Entity {
        let wrapper = Entity()
        wrapper.name = "realisticAvatar"

        let bounds = entity.visualBounds(relativeTo: nil)
        let height = bounds.extents.y
        let scale = height > 0 ? targetHeight / height : 1

        entity.scale = SIMD3<Float>(repeating: scale)
        // 以包围盒为基准摆正到原点
        entity.position = SIMD3<Float>(
            -bounds.center.x * scale,
            -bounds.min.y * scale,
            -bounds.center.z * scale
        )

        sampleContours(entity)

        // 调试：输出实测轮廓，便于校准衣物贴合参数
        print("[FitRoom] avatar height=\(height) scale=\(scale) bands=\(contours.count)")
        var probe: Float = 0.10
        while probe <= 1.65 {
            let c = contour(at: probe)
            print(String(format: "[FitRoom] y=%.2f halfWidth=%.3f halfDepth=%.3f inner=%.3f", probe, c.halfWidth, c.halfDepth, c.innerWidth))
            probe += 0.10
        }

        wrapper.addChild(entity)
        return wrapper
    }
}

// MARK: - 可换装衣物层

extension RealisticAvatarStore {
    /// 一个身高分层上的身体轮廓（半宽 / 半深，单位米）
    struct Contour {
        var halfWidth: Float
        var halfDepth: Float
        var innerWidth: Float
        /// 该身高段身体在 z 方向的中线（胸腔偏前、肩背偏后，必须跟随）
        var centerZ: Float = 0

        init(halfWidth: Float, halfDepth: Float, innerWidth: Float, centerZ: Float = 0) {
            self.halfWidth = halfWidth
            self.halfDepth = halfDepth
            self.innerWidth = innerWidth
            self.centerZ = centerZ
        }
    }

    /// 按 2cm 分带从网格顶点统计出的身体轮廓，用来把衣物贴合到写真模型上。
    nonisolated(unsafe) private static var contours: [Int: Contour] = [:]
    private static let bandSize: Float = 0.02

    /// 在归一化时顺便采集轮廓（每个身高带取 |x| 直方图的第一段连续区间，
    /// 这样贴在身侧的手臂不会被算进躯干宽度）。
    private static func sampleContours(_ entity: Entity) {
        // 每带收集 |x| / |z| 采样，最后用分位数取轮廓：
        // 第一段连续区间的做法会被贴身手臂撑爆（半宽量到 0.22，而躯干实际 ~0.15）。
        var bandXs: [Int: [Float]] = [:]
        var bandZs: [Int: [Float]] = [:]

        func ingest(_ local: SIMD3<Float>) {
            guard local.y.isFinite, local.x.isFinite, local.z.isFinite else { return }
            let band = Int((local.y / bandSize).rounded(.down))
            guard band >= 0, band <= 100 else { return }
            bandXs[band, default: []].append(abs(local.x))
            bandZs[band, default: []].append(local.z)
        }

        // 模型是 Z-up 导出的，up-axis 旋转挂在节点变换里；必须沿矩阵链变换到 root 父空间，
        // 否则在原始 vertex 空间按 y 分带会量到深度方向，衣物尺寸会完全离谱。
        var stack: [(Entity, simd_float4x4)] = [(entity, entity.transform.matrix)]
        while let (node, matrix) = stack.popLast() {
            if let model = node as? ModelEntity, let mesh = model.model?.mesh {
                for part in mesh.contents.models.flatMap({ $0.parts }) {
                    for position in part.positions where position.y.isFinite && position.x.isFinite {
                        let p = matrix * SIMD4<Float>(position.x, position.y, position.z, 1)
                        ingest(SIMD3<Float>(p.x, p.y, p.z))
                    }
                }
            }
            for child in node.children {
                stack.append((child, matrix * child.transform.matrix))
            }
        }

        var result: [Int: Contour] = [:]
        for (band, xs) in bandXs {
            guard !xs.isEmpty else { continue }
            let halfWidth = percentile(xs, 0.70)
            let signedZ = bandZs[band] ?? xs
            let halfDepth = max(percentile(signedZ.map { abs($0) }, 0.90), 0.03)
            if band == Int(0.90 / bandSize) || band == Int(1.26 / bandSize) || band == Int(1.38 / bandSize) {
                print(String(format: "[FitRoom] diag y=%.2f z=%.3f..%.3f halfWidth=%.3f",
                             (Float(band) + 0.5) * bandSize,
                             signedZ.min() ?? 0, signedZ.max() ?? 0, halfWidth))
            }
            let zMin = signedZ.min() ?? 0
            let zMax = signedZ.max() ?? 0
            result[band] = Contour(
                halfWidth: max(halfWidth, 0.02),
                halfDepth: halfDepth,
                innerWidth: 0,
                centerZ: (zMin + zMax) * 0.5
            )
        }
        contours = result
    }

    /// 取分位数（0...1），用于从顶点分布里估计身体轮廓，避开手臂和发梢等离群顶点
    private static func percentile(_ values: [Float], _ p: Float) -> Float {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let clamped = min(max(p, 0), 1)
        let index = Int(Float(sorted.count - 1) * clamped)
        return sorted[index]
    }

    private static func contour(at y: Float) -> Contour {
        let key = Int((y / bandSize).rounded(.down))
        var best: Contour?
        var bestDistance = Int.max
        for (band, contour) in contours where abs(band - key) <= 3 {
            let distance = abs(band - key)
            if distance < bestDistance {
                bestDistance = distance
                best = contour
            }
        }
        if let best, best.halfWidth > 0.01 {
            return best
        }
        // 兜底：按 1.72m 标准体型估算
        let t = min(max(y / 1.72, 0), 1)
        let half = 0.075 + 0.09 * sin(t * .pi * 0.85)
        return Contour(halfWidth: half, halfDepth: half * 0.6, innerWidth: 0)
    }

    /// 按当前搭配生成衣物层（坐标系与归一化后的模型一致：脚底 y=0，身高 1.72m）
    static func makeClothing(
        selections: [GarmentSlot: GarmentSelection]
    ) -> Entity {
        let root = Entity()
        root.name = "clothing"

        for slot in GarmentSlot.allCases {
            guard let selection = selections[slot],
                  let asset = GarmentCatalog.asset(id: selection.assetID) else { continue }
            let material = garmentMaterial(for: asset)
            let node: Entity?
            switch asset.style {
            case .basicTee:
                node = makeTop(material: material, longSleeve: false, projection: .top)
            case .longSleeve, .hoodie:
                node = makeTop(material: material, longSleeve: true, projection: .top)
            case .vest:
                node = makeTop(
                    material: material,
                    longSleeve: false,
                    sleeves: false,
                    bottomY: 0.845,
                    projection: .top
                )
            case .jacket:
                node = makeOuterwear(material: material, isCoat: false, projection: .outer)
            case .coat:
                node = makeOuterwear(material: material, isCoat: true, projection: .outer)
            case .straightJeans:
                node = makeBottom(material: material, length: 0.10, width: 1.0, projection: .bottom)
            case .shorts:
                node = makeBottom(material: material, length: 0.58, width: 1.06, projection: .bottom)
            case .sneakers:
                node = makeShoes(material: material, highTop: false, projection: .shoe)
            case .crossbodyBag:
                node = makeCrossbodyBag(material: material, projection: .bag)
            case .toteBag:
                node = makeToteBag(material: material, projection: .bag)
            case .sunglasses:
                node = makeSunglasses(material: material)
            }
            node?.name = "garment.\(asset.id)"
            if let node {
                root.addChild(node)
            }
        }
        return root
    }

    // MARK: 真实素材纹理

    /// 平面投影范围：把衣物网格的 (x, y) 映射到图集的左半（正面）或右半（背面）
    struct TextureProjection {
        var xMin: Float
        var xMax: Float
        var yMin: Float
        var yMax: Float

        static let top = TextureProjection(xMin: -0.235, xMax: 0.235, yMin: 0.80, yMax: 1.50)
        static let outer = TextureProjection(xMin: -0.260, xMax: 0.260, yMin: 0.66, yMax: 1.54)
        static let bottom = TextureProjection(xMin: -0.195, xMax: 0.195, yMin: 0.02, yMax: 1.02)
        static let shoe = TextureProjection(xMin: -0.195, xMax: 0.195, yMin: 0.00, yMax: 0.24)
        static let bag = TextureProjection(xMin: 0.040, xMax: 0.400, yMin: 0.60, yMax: 1.08)
    }

    /// 每个顶点的 UV：正反面各取图集的一半，背面水平镜像，读起来才不反
    static func textureCoordinate(
        _ position: SIMD3<Float>,
        normalZ: Float,
        projection: TextureProjection
    ) -> SIMD2<Float> {
        let width = max(projection.xMax - projection.xMin, 0.001)
        let height = max(projection.yMax - projection.yMin, 0.001)
        let tx = min(max((position.x - projection.xMin) / width, 0), 1)
        let ty = min(max((projection.yMax - position.y) / height, 0), 1)
        let u = normalZ >= 0 ? 0.01 + tx * 0.48 : 0.51 + (1 - tx) * 0.48
        return SIMD2<Float>(u, ty)
    }

    static func garmentMaterial(for asset: GarmentAsset) -> Material {
        var material = PhysicallyBasedMaterial()
        material.roughness = .init(floatLiteral: 0.9)
        material.metallic = .init(floatLiteral: 0.0)
        if let texture = GarmentTextures.atlas(asset.textureID) {
            material.baseColor = .init(tint: .white, texture: .init(texture))
        } else {
            material.baseColor = .init(tint: UIColor(hex: asset.defaultColor.hex))
        }
        return material
    }

    static func garmentMaterial(color: UIColor) -> Material {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = .init(floatLiteral: 0.9)
        material.metallic = .init(floatLiteral: 0.0)
        return material
    }

    // MARK: 部件

    private static func makeTop(
        material: Material,
        longSleeve: Bool,
        sleeves: Bool = true,
        bottomY: Float = 0.832,
        extraWidth: Float = 0.022,
        extraDepth: Float = 0.028,
        shoulderFloor: Float = 0.180,
        sleeveGain: Float = 1.0,
        projection: TextureProjection
    ) -> Entity {
        let group = Entity()

        // 躯干：沿实测轮廓外扩，并跟随身体中线（胸偏前、肩背偏后）；
        // 到脖子自然收口成圆领，实测分位在肩部偏低，这里给保底宽度防止陷肩。
        var sections: [EllipseSection] = []
        var y: Float = bottomY
        while y <= 1.47 {
            let c = contour(at: y)
            if y > 1.31 && c.halfWidth < 0.10 { break }
            let floorWidth: Float = y > 1.30 ? shoulderFloor : (y > 1.10 ? 0.150 : 0.154)
            sections.append(EllipseSection(
                y: y,
                rx: max(c.halfWidth, floorWidth) + extraWidth,
                rz: c.halfDepth + extraDepth,
                cz: c.centerZ
            ))
            y += 0.028
        }
        if sections.count >= 2, let mesh = ellipticalStack(sections: sections, segments: 48, projection: projection) {
            group.addChild(ModelEntity(mesh: mesh, materials: [material]))
        }

        guard sleeves else { return group }

        // 袖子：沿"肩顶 → 肩外 → 上臂 → 腕"的曲线扫掠，做出肩膀圆过渡而不是直筒
        let torso = contour(at: 1.30)
        let cz = torso.centerZ
        let sleevePath: [SIMD3<Float>] = [
            SIMD3<Float>(0.082, 1.386, cz),
            SIMD3<Float>(0.132, 1.374, cz),
            SIMD3<Float>(0.176, 1.336, cz),
            SIMD3<Float>(0.202, 1.246, cz),
            SIMD3<Float>(0.206, 1.108, cz),
            SIMD3<Float>(longSleeve ? 0.198 : 0.200, longSleeve ? 0.974 : 1.140, cz)
        ]
        let sleeveRadii: [Float] = longSleeve
            ? [0.086, 0.088, 0.082, 0.070, 0.060, 0.050]
            : [0.086, 0.088, 0.082, 0.070, 0.060, 0.058]
        for side in [-1.0 as Float, 1.0 as Float] {
            let path = sleevePath.map { SIMD3<Float>($0.x * side * sleeveGain, $0.y, $0.z) }
            let radii = sleeveRadii.map { $0 * sleeveGain }
            if let sleeve = sweepTube(path: path, radii: radii, segments: 26, projection: projection) {
                group.addChild(ModelEntity(mesh: sleeve, materials: [material]))
            }
        }
        return group
    }

    /// 外套：在贴身衣物外面再套一层，夹克到胯、风衣到膝，并补一圈领口
    private static func makeOuterwear(
        material: Material,
        isCoat: Bool,
        projection: TextureProjection
    ) -> Entity {
        let group = Entity()
        let shell = makeTop(
            material: material,
            longSleeve: true,
            bottomY: isCoat ? 0.700 : 0.840,
            extraWidth: isCoat ? 0.078 : 0.052,
            extraDepth: isCoat ? 0.080 : 0.058,
            shoulderFloor: 0.200,
            sleeveGain: isCoat ? 1.10 : 1.05,
            projection: projection
        )
        group.addChild(shell)

        var collar: [EllipseSection] = []
        var y: Float = 1.420
        while y <= 1.500 {
            let c = contour(at: y)
            let radius = max(c.halfWidth, 0.072) + 0.026
            collar.append(EllipseSection(y: y, rx: radius, rz: c.halfDepth + 0.032, cz: c.centerZ))
            y += 0.020
        }
        if let mesh = ellipticalStack(sections: collar, segments: 40, projection: projection) {
            group.addChild(ModelEntity(mesh: mesh, materials: [material]))
        }
        return group
    }

    /// 斜挎包：肩到髋的斜向背带 + 髋部方包
    private static func makeCrossbodyBag(material: Material, projection: TextureProjection) -> Entity {
        let group = Entity()
        let strapPath: [SIMD3<Float>] = [
            SIMD3<Float>(-0.150, 1.380, 0.020),
            SIMD3<Float>(-0.020, 1.230, 0.150),
            SIMD3<Float>(0.110, 1.060, 0.150),
            SIMD3<Float>(0.168, 0.980, 0.140)
        ]
        if let strap = sweepTube(
            path: strapPath,
            radii: Array(repeating: 0.013, count: strapPath.count),
            segments: 12,
            projection: projection
        ) {
            group.addChild(ModelEntity(mesh: strap, materials: [material]))
        }

        if let body = planarBox(center: [0.176, 0.905, 0.132], size: [0.190, 0.155, 0.075], projection: projection) {
            group.addChild(ModelEntity(mesh: body, materials: [material]))
        }
        return group
    }

    /// 托特包：垂在左手边的大方包 + 两根提手
    private static func makeToteBag(material: Material, projection: TextureProjection) -> Entity {
        let group = Entity()
        if let body = planarBox(center: [0.278, 0.790, 0.050], size: [0.215, 0.255, 0.090], projection: projection) {
            group.addChild(ModelEntity(mesh: body, materials: [material]))
        }
        for side in [-1.0 as Float, 1.0 as Float] {
            if let handle = planarBox(
                center: [0.278 + side * 0.062, 0.972, 0.050],
                size: [0.016, 0.120, 0.016],
                projection: projection
            ) {
                group.addChild(ModelEntity(mesh: handle, materials: [material]))
            }
        }
        return group
    }

    /// 墨镜：两片镜片 + 鼻梁 + 镜腿，挂在眼部高度
    private static func makeSunglasses(material: Material) -> Entity {
        let group = Entity()
        let eyeY: Float = 1.615

        for side in [-1.0 as Float, 1.0 as Float] {
            let lens = ModelEntity(
                mesh: .generateBox(width: 0.070, height: 0.033, depth: 0.014, cornerRadius: 0.012),
                materials: [material]
            )
            lens.position = [side * 0.047, eyeY, 0.078]
            group.addChild(lens)

            let temple = ModelEntity(
                mesh: .generateBox(width: 0.008, height: 0.008, depth: 0.070, cornerRadius: 0.003),
                materials: [material]
            )
            temple.position = [side * 0.086, eyeY, 0.040]
            group.addChild(temple)
        }

        let bridge = ModelEntity(
            mesh: .generateBox(width: 0.030, height: 0.008, depth: 0.010, cornerRadius: 0.004),
            materials: [material]
        )
        bridge.position = [0, eyeY, 0.078]
        group.addChild(bridge)
        return group
    }

    private static func makeBottom(
        material: Material,
        length: Float,
        width: Float,
        projection: TextureProjection
    ) -> Entity {
        let group = Entity()
        let hipY: Float = 0.985
        let crotchY: Float = 0.845
        let legCenter: Float = 0.082

        // 胯部：单管，避免两条腿之间出现裂缝和腰部缺口
        var hipSections: [EllipseSection] = []
        var hipCursor = crotchY
        while hipCursor <= hipY {
            let t = min(max((hipCursor - crotchY) / (hipY - crotchY), 0), 1)
            hipSections.append(EllipseSection(
                y: hipCursor,
                rx: 0.152 + (0.140 - 0.152) * t,
                rz: 0.116 + (0.106 - 0.116) * t
            ))
            hipCursor += 0.035
        }
        if let mesh = ellipticalStack(sections: hipSections, segments: 40, projection: projection) {
            group.addChild(ModelEntity(mesh: mesh, materials: [material]))
        }

        for side in [-1.0 as Float, 1.0 as Float] {
            var sections: [EllipseSection] = []
            var y = length
            while y <= crotchY + 0.03 {
                let t = min(max((crotchY - y) / max(crotchY - length, 0.01), 0), 1)
                let radius = (0.072 - 0.014 * t) * width
                sections.append(EllipseSection(
                    y: y,
                    rx: radius,
                    rz: radius * 0.95,
                    cx: side * legCenter * (1 - 0.05 * t)
                ))
                y += 0.045
            }
            if let mesh = ellipticalStack(sections: sections, segments: 32, projection: projection) {
                group.addChild(ModelEntity(mesh: mesh, materials: [material]))
            }
        }
        return group
    }

    private static func makeShoes(
        material: Material,
        highTop: Bool,
        projection: TextureProjection
    ) -> Entity {
        let group = Entity()
        let centerX: Float = 0.080
        let top: Float = highTop ? 0.22 : 0.13

        for side in [-1.0 as Float, 1.0 as Float] {
            var sections: [EllipseSection] = []
            var y: Float = 0.005
            while y <= top {
                let taper: Float = y < 0.05 ? 1.0 : (y > 0.09 ? 0.60 : 0.82)
                sections.append(EllipseSection(
                    y: y,
                    rx: 0.045 * taper,
                    rz: 0.105 * taper,
                    cx: side * centerX,
                    cz: 0.026
                ))
                y += 0.02
            }
            if let mesh = ellipticalStack(sections: sections, segments: 28, projection: projection) {
                group.addChild(ModelEntity(mesh: mesh, materials: [material]))
            }
        }
        return group
    }

    private static func clothMaterial(color: UIColor) -> Material {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = .init(floatLiteral: 0.88)
        material.metallic = .init(floatLiteral: 0.0)
        return material
    }
}

// MARK: - 几何工具

struct EllipseSection {
    var y: Float
    var rx: Float
    var rz: Float
    var cx: Float = 0
    var cz: Float = 0
}

extension RealisticAvatarStore {
    /// 沿 Y 轴堆叠椭圆截面，生成带端盖的筒体
    static func ellipticalStack(
        sections: [EllipseSection],
        segments: Int,
        projection: TextureProjection? = nil
    ) -> MeshResource? {
        guard sections.count >= 2, segments >= 3 else { return nil }

        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        var indices: [UInt32] = []

        for section in sections {
            for index in 0..<segments {
                let angle = Float(index) / Float(segments) * 2 * .pi
                let cosA = cos(angle)
                let sinA = sin(angle)
                let position = SIMD3<Float>(
                    section.cx + cosA * section.rx,
                    section.y,
                    section.cz + sinA * section.rz
                )
                positions.append(position)
                let normal = simd_normalize(SIMD3<Float>(cosA / max(section.rx, 1e-4), 0, sinA / max(section.rz, 1e-4)))
                normals.append(normal)
                if let projection {
                    uvs.append(textureCoordinate(position, normalZ: normal.z, projection: projection))
                }
            }
        }

        for s in 0..<(sections.count - 1) {
            for i in 0..<segments {
                let a = UInt32(s * segments + i)
                let b = UInt32(s * segments + (i + 1) % segments)
                let c = UInt32((s + 1) * segments + i)
                let d = UInt32((s + 1) * segments + (i + 1) % segments)
                indices.append(contentsOf: [a, c, b, b, c, d])
            }
        }

        // 端盖
        for (section, isTop) in [(sections[0], false), (sections[sections.count - 1], true)] {
            let centerIndex = UInt32(positions.count)
            let center = SIMD3<Float>(section.cx, section.y, section.cz)
            positions.append(center)
            normals.append(SIMD3<Float>(0, isTop ? 1 : -1, 0))
            if let projection {
                uvs.append(textureCoordinate(center, normalZ: isTop ? 1 : -1, projection: projection))
            }
            let base = UInt32(positions.count - 1 - segments)
            for i in 0..<segments {
                let a = base + UInt32(i)
                let b = base + UInt32((i + 1) % segments)
                if isTop {
                    indices.append(contentsOf: [centerIndex, a, b])
                } else {
                    indices.append(contentsOf: [centerIndex, b, a])
                }
            }
        }

        return makeDoubleSidedMesh(
            name: "cloth",
            positions: positions,
            normals: normals,
            uvs: projection == nil ? nil : uvs,
            indices: indices
        )
    }

    /// 轴对齐方盒，六个面各自用平面投影取 UV（包、提手这类刚性配饰）
    static func planarBox(
        center: SIMD3<Float>,
        size: SIMD3<Float>,
        projection: TextureProjection
    ) -> MeshResource? {
        let hx = size.x / 2, hy = size.y / 2, hz = size.z / 2

        // 每个面：法线 + 四个角（逆时针），UV 由顶点位置投影得到
        let faces: [(SIMD3<Float>, [SIMD3<Float>])] = [
            (SIMD3(0, 0, 1), [SIMD3(-hx, -hy, hz), SIMD3(hx, -hy, hz), SIMD3(hx, hy, hz), SIMD3(-hx, hy, hz)]),
            (SIMD3(0, 0, -1), [SIMD3(hx, -hy, -hz), SIMD3(-hx, -hy, -hz), SIMD3(-hx, hy, -hz), SIMD3(hx, hy, -hz)]),
            (SIMD3(1, 0, 0), [SIMD3(hx, -hy, hz), SIMD3(hx, -hy, -hz), SIMD3(hx, hy, -hz), SIMD3(hx, hy, hz)]),
            (SIMD3(-1, 0, 0), [SIMD3(-hx, -hy, -hz), SIMD3(-hx, -hy, hz), SIMD3(-hx, hy, hz), SIMD3(-hx, hy, -hz)]),
            (SIMD3(0, 1, 0), [SIMD3(-hx, hy, hz), SIMD3(hx, hy, hz), SIMD3(hx, hy, -hz), SIMD3(-hx, hy, -hz)]),
            (SIMD3(0, -1, 0), [SIMD3(-hx, -hy, -hz), SIMD3(hx, -hy, -hz), SIMD3(hx, -hy, hz), SIMD3(-hx, -hy, hz)])
        ]

        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        var indices: [UInt32] = []

        for (normal, corners) in faces {
            let base = UInt32(positions.count)
            for corner in corners {
                let position = center + corner
                positions.append(position)
                normals.append(normal)
                uvs.append(textureCoordinate(position, normalZ: normal.z, projection: projection))
            }
            indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
        }

        return makeDoubleSidedMesh(name: "box", positions: positions, normals: normals, uvs: uvs, indices: indices)
    }

    /// 沿任意两点生成锥台（用于袖子）
    static func taperedTube(
        from start: SIMD3<Float>,
        to end: SIMD3<Float>,
        startRadius: Float,
        endRadius: Float,
        segments: Int
    ) -> MeshResource? {
        let axis = end - start
        let length = simd_length(axis)
        guard length > 1e-4 else { return nil }
        let dir = axis / length
        let up = abs(dir.y) > 0.9 ? SIMD3<Float>(1, 0, 0) : SIMD3<Float>(0, 1, 0)
        let u = simd_normalize(simd_cross(dir, up))
        let v = simd_normalize(simd_cross(dir, u))

        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []

        for ring in 0...1 {
            let center = ring == 0 ? start : end
            let radius = ring == 0 ? startRadius : endRadius
            for index in 0..<segments {
                let angle = Float(index) / Float(segments) * 2 * .pi
                let offset = u * cos(angle) + v * sin(angle)
                positions.append(center + offset * radius)
                normals.append(offset)
            }
        }

        for i in 0..<segments {
            let a = UInt32(i)
            let b = UInt32((i + 1) % segments)
            let c = UInt32(segments + i)
            let d = UInt32(segments + (i + 1) % segments)
            indices.append(contentsOf: [a, b, c, b, d, c])
        }

        return makeDoubleSidedMesh(name: "sleeve", positions: positions, normals: normals, indices: indices)
    }

    /// 生成双面网格：布料壳体很薄，避免因绕序/正面剔除出现镂空
    private static func makeDoubleSidedMesh(
        name: String,
        positions: [SIMD3<Float>],
        normals: [SIMD3<Float>],
        uvs: [SIMD2<Float>]? = nil,
        indices: [UInt32]
    ) -> MeshResource? {
        let count = UInt32(positions.count)
        let allPositions = positions + positions
        let allNormals = normals + normals.map { -$0 }
        var allIndices = indices
        allIndices.reserveCapacity(indices.count * 2)

        var index = 0
        while index + 2 < indices.count {
            allIndices.append(contentsOf: [
                indices[index + 2] + count,
                indices[index + 1] + count,
                indices[index] + count
            ])
            index += 3
        }

        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffers.Positions(allPositions)
        descriptor.normals = MeshBuffers.Normals(allNormals)
        if let uvs, uvs.count == positions.count {
            descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(uvs + uvs)
        }
        descriptor.primitives = .triangles(allIndices)
        return try? MeshResource.generate(from: [descriptor])
    }

    /// 沿折线路径扫掠椭圆截面（用于袖子这种带肩部转折的部件）
    static func sweepTube(
        path: [SIMD3<Float>],
        radii: [Float],
        segments: Int = 24,
        projection: TextureProjection? = nil
    ) -> MeshResource? {
        guard path.count >= 2, path.count == radii.count, segments >= 3 else { return nil }

        var frames: [(center: SIMD3<Float>, u: SIMD3<Float>, v: SIMD3<Float>, r: Float)] = []
        for index in 0..<path.count {
            let prev = index > 0 ? path[index - 1] : path[index]
            let next = index < path.count - 1 ? path[index + 1] : path[index]
            var dir = next - prev
            if simd_length(dir) < 1e-5 { dir = SIMD3<Float>(0, -1, 0) }
            dir = simd_normalize(dir)
            var up = SIMD3<Float>(0, 0, 1)
            if abs(simd_dot(dir, up)) > 0.95 { up = SIMD3<Float>(0, 1, 0) }
            let u = simd_normalize(simd_cross(dir, up))
            let v = simd_normalize(simd_cross(dir, u))
            frames.append((path[index], u, v, radii[index]))
        }

        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        var indices: [UInt32] = []

        for frame in frames {
            for k in 0..<segments {
                let angle = Float(k) / Float(segments) * 2 * .pi
                let normal = frame.u * cos(angle) + frame.v * sin(angle)
                let position = frame.center + normal * frame.r
                positions.append(position)
                normals.append(normal)
                if let projection {
                    uvs.append(textureCoordinate(position, normalZ: normal.z, projection: projection))
                }
            }
        }
        for s in 0..<(frames.count - 1) {
            for k in 0..<segments {
                let a = UInt32(s * segments + k)
                let b = UInt32(s * segments + (k + 1) % segments)
                let c = UInt32((s + 1) * segments + k)
                let d = UInt32((s + 1) * segments + (k + 1) % segments)
                indices.append(contentsOf: [a, c, b, b, c, d])
            }
        }
        // 两端封口
        for (frameIndex, isStart) in [(0, true), (frames.count - 1, false)] {
            let frame = frames[frameIndex]
            let centerIndex = UInt32(positions.count)
            positions.append(frame.center)
            let dirSign: Float = isStart ? -1 : 1
            normals.append(simd_normalize(path[min(frames.count - 1, max(0, frameIndex + (isStart ? 0 : 0)))] - frame.center + SIMD3<Float>(0, dirSign, 0) * 0.0001))
            if let projection {
                uvs.append(textureCoordinate(frame.center, normalZ: 1, projection: projection))
            }
            let base = UInt32(frameIndex * segments)
            for k in 0..<segments {
                let a = base + UInt32(k)
                let b = base + UInt32((k + 1) % segments)
                if isStart {
                    indices.append(contentsOf: [centerIndex, a, b])
                } else {
                    indices.append(contentsOf: [centerIndex, b, a])
                }
            }
        }

        return makeDoubleSidedMesh(
            name: "sleeve",
            positions: positions,
            normals: normals,
            uvs: projection == nil ? nil : uvs,
            indices: indices
        )
    }
}

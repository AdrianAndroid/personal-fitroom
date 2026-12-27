import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// 录入：把已有图片按方位放进 8 个槽里，点「完成」入库。
///
/// 从衣橱左上角 ＋ 进来只有两种：录入人像 / 录入衣服，所以这里不再问「导入什么」，
/// 也没有「先选一堆图、再逐张贴方位」那两步——方位就是界面本身。
struct ImportWizardView: View {
    enum Mode: String, Identifiable {
        case avatar
        case garment

        var id: String { rawValue }

        var kind: WardrobeKind { self == .avatar ? .avatar : .garment }
        var title: String { self == .avatar ? "录入人像" : "录入衣服" }
        var hint: String {
            self == .avatar
                ? "同一个人的整人图。只放正面也能用，缺的面自动退到最近的一面。"
                : "这件衣服的平铺 / 商品图。有背面就放上，没有也行。"
        }
        var defaultName: String { self == .avatar ? "我的人像" : "我的衣服" }

        /// 人像要八个方位（全身）；衣服只要正面 + 背面两张平铺图
        var angles: [TryOn2DViewAngle] {
            self == .avatar ? TryOn2DViewAngle.allCases : [.front, .back]
        }

        /// 槽位标题：衣服说的是「正面图 / 背面图」，不是人的朝向
        func slotTitle(_ angle: TryOn2DViewAngle) -> String {
            switch self {
            case .avatar:
                return angle == .front ? "\(angle.title) · 必填" : angle.title
            case .garment:
                return angle == .front ? "正面图 · 必填" : "背面图"
            }
        }

        /// 空槽底下的那行字：告诉用户照着示例怎么拍
        func guideLine(_ angle: TryOn2DViewAngle) -> String {
            switch self {
            case .avatar:
                return "照这个站位，拍全身"
            case .garment:
                return angle == .front ? "平铺或挂拍，拍全整件" : "拍背面，别漏下摆"
            }
        }

        /// 示例底图的浓度：人像浅一点，衣服更浅（避免盖住「这是衣服入口」的直觉）
        var guideOpacity: Double { self == .avatar ? 0.4 : 0.3 }

        /// 衣服是平铺图集裁半，不需要灰度化
        var guideSaturation: Double { self == .avatar ? 0 : 1 }

        @MainActor
        func guideImage(_ angle: TryOn2DViewAngle, maxPixel: CGFloat = 600) -> UIImage? {
            self == .avatar
                ? TryOn2DLibrary.guideImage(angle, maxPixel: maxPixel)
                : TryOn2DLibrary.garmentGuideImage(angle, maxPixel: maxPixel)
        }
    }

    var mode: Mode
    var onImported: (WardrobeItem) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss

    @State private var slots: [TryOn2DViewAngle: ImportImage] = [:]
    @State private var slot: GarmentSlot = .top
    @State private var name: String
    @State private var errorText: String?
    @State private var loadingAngle: TryOn2DViewAngle?

    // 单槽选一张
    @State private var showingSinglePicker = false
    @State private var singleItem: PhotosPickerItem?
    @State private var pendingAngle: TryOn2DViewAngle?

    // 一次选多张
    @State private var showingBatchPicker = false
    @State private var batchItems: [PhotosPickerItem] = []

    @State private var previewAngle: TryOn2DViewAngle?
    @State private var guidePreview: TryOn2DViewAngle?
    @State private var didSetDefaultName = false

    init(mode: Mode, onImported: @escaping (WardrobeItem) -> Void = { _ in }) {
        self.mode = mode
        self.onImported = onImported
        _name = State(initialValue: mode.defaultName)
    }

    private var hasFront: Bool { slots[.front] != nil }
    private var filledCount: Int { slots.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    quickGuide

                    grid

                    headerRow

                    if mode == .garment {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("类别")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(FitRoomTheme.secondary)
                            Picker("类别", selection: $slot) {
                                ForEach(GarmentSlot.allCases) { slot in
                                    Text(slot.displayName).tag(slot)
                                }
                            }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("importGarmentSlot")
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("名称")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(FitRoomTheme.secondary)
                        TextField(mode.defaultName, text: $name)
                            .textFieldStyle(.plain)
                            .font(.system(size: 14))
                            .padding(.horizontal, 12)
                            .frame(height: 44)
                            .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .accessibilityIdentifier("importName")
                    }

                    if let errorText {
                        Text(errorText)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.red)
                    }

                    Text("图片会存进「我的库」，和示例素材一样能改名、能删。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(FitRoomTheme.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 100)
            }
            .background(FitRoomTheme.background.ignoresSafeArea())
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { footer }
            .photosPicker(isPresented: $showingSinglePicker, selection: $singleItem, matching: .images)
            .photosPicker(
                isPresented: $showingBatchPicker,
                selection: $batchItems,
                maxSelectionCount: mode.angles.count,
                matching: .images
            )
            .onChange(of: singleItem) { _, item in
                guard let item, let angle = pendingAngle else { return }
                loadSingle(item, into: angle)
            }
            .onChange(of: batchItems) { _, items in
                loadBatch(items)
            }
            .sheet(item: $previewAngle) { angle in
                previewSheet(angle)
            }
            .sheet(item: $guidePreview) { angle in
                guideSheet(angle)
            }
        }
    }

    // MARK: - 方位网格

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
            ForEach(mode.angles) { angle in
                cell(angle)
            }
        }
    }

    private func cell(_ angle: TryOn2DViewAngle) -> some View {
        Group {
            if let image = slots[angle] {
                filledCell(angle, image: image)
            } else {
                emptyCell(angle)
            }
        }
    }

    /// 空槽：叠一层该方位的示例图，让人一眼知道「拍成什么样」
    private func emptyCell(_ angle: TryOn2DViewAngle) -> some View {
        Button {
            openPicker(for: angle)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(FitRoomTheme.surface)

                if let guide = mode.guideImage(angle) {
                    Image(uiImage: guide)
                        .resizable()
                        .scaledToFit()
                        .saturation(mode.guideSaturation)
                        .opacity(mode.guideOpacity)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.vertical, 14)
                }

                Circle()
                    .strokeBorder(FitRoomTheme.ink.opacity(0.26), lineWidth: 1)
                    .frame(width: 34, height: 34)
                    .overlay(
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .ultraLight))
                            .foregroundStyle(FitRoomTheme.ink.opacity(0.65))
                    )
                    .offset(y: -8)

                VStack(alignment: .leading, spacing: 3) {
                    Text(mode.slotTitle(angle))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(FitRoomTheme.ink)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(.white.opacity(0.75), in: Capsule())
                    Text(mode.guideLine(angle))
                        .font(.system(size: 9.5))
                        .foregroundStyle(FitRoomTheme.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(7)

                if loadingAngle == angle {
                    Color.black.opacity(0.25)
                    ProgressView().tint(.white)
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        FitRoomTheme.ink.opacity(0.15),
                        style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
                    )
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                guidePreview = angle
            } label: {
                Label("查看这个方位的示例", systemImage: "person.crop.rectangle")
            }
        }
        .accessibilityIdentifier("importSlot_\(angle.fileName)")
        .accessibilityLabel("\(angle.title)方位，示例已就位，点击选图")
    }

    /// 已填槽：全彩预览，不再叠示例底图
    private func filledCell(_ angle: TryOn2DViewAngle, image: ImportImage) -> some View {
        Button {
            previewAngle = angle
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(FitRoomTheme.surface)

                if let ui = UIImage(data: image.data) {
                    Image(uiImage: ui)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.vertical, 6)
                }

                if loadingAngle == angle {
                    Color.black.opacity(0.25)
                    ProgressView().tint(.white)
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(alignment: .topLeading) {
                Text(mode == .garment ? mode.slotTitle(angle) : angle.title)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(.black.opacity(0.45), in: Capsule())
                    .padding(6)
            }
            .overlay(alignment: .topTrailing) {
                Button {
                    slots[angle] = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(.black.opacity(0.45), in: Circle())
                }
                .buttonStyle(.plain)
                .padding(6)
                .accessibilityLabel("清除\(angle.title)")
            }
            .overlay(alignment: .bottomTrailing) {
                Text("点开可换")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(.black.opacity(0.35), in: Capsule())
                    .padding(6)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("importSlot_\(angle.fileName)")
    }

    private var quickGuide: some View {
        VStack(alignment: .leading, spacing: 5) {
            switch mode {
            case .avatar:
                HStack(spacing: 6) {
                    guideChip("① 纯色墙前，全身入画")
                    guideChip("② 8 个方位同一姿势")
                }
                guideChip("③ 只填正面也能先用，其余可后补")
            case .garment:
                HStack(spacing: 6) {
                    guideChip("① 平铺或挂拍，背景干净")
                    guideChip("② 正、背面各一张")
                }
                guideChip("③ 只填正面也能先用，背面可后补")
            }
        }
    }

    private func guideChip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5))
            .foregroundStyle(FitRoomTheme.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(FitRoomTheme.surface, in: Capsule())
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            Text("已放 \(filledCount)/\(mode.angles.count)，正面必填")
                .font(.system(size: 11))
                .foregroundStyle(FitRoomTheme.secondary)
            Spacer(minLength: 6)
            Button {
                showingBatchPicker = true
            } label: {
                Label("一次选多张", systemImage: "photo.stack")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(FitRoomTheme.accent)
            }
            .accessibilityIdentifier("importBatchPick")
        }
    }

    // MARK: - 底部

    private var footer: some View {
        Button {
            save()
        } label: {
            Text("完成")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(hasFront ? FitRoomTheme.accent : FitRoomTheme.ink.opacity(0.15),
                            in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!hasFront)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(.ultraThinMaterial)
        .accessibilityIdentifier("importDone")
    }

    // MARK: - 预览

    private func guideSheet(_ angle: TryOn2DViewAngle) -> some View {
        NavigationStack {
            VStack(spacing: 14) {
                if let guide = mode.guideImage(angle, maxPixel: 1400) {
                    Image(uiImage: guide)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                } else {
                    Text("这一面还没有示例图")
                        .font(.system(size: 13))
                        .foregroundStyle(FitRoomTheme.secondary)
                }
                Text(mode.guideLine(angle))
                    .font(.system(size: 12))
                    .foregroundStyle(FitRoomTheme.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(FitRoomTheme.background.ignoresSafeArea())
            .navigationTitle("\(angle.title)示例")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { guidePreview = nil }
                }
            }
        }
    }

    private func previewSheet(_ angle: TryOn2DViewAngle) -> some View {
        NavigationStack {
            VStack(spacing: 12) {
                if let image = slots[angle].flatMap({ UIImage(data: $0.data) }) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                HStack(spacing: 10) {
                    Button {
                        slots[angle] = nil
                        previewAngle = nil
                    } label: {
                        Label("删除", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)

                    Button {
                        previewAngle = nil
                        openPicker(for: angle)
                    } label: {
                        Label("换一张", systemImage: "arrow.triangle.2.circlepath")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(FitRoomTheme.accent)
                }
            }
            .padding(16)
            .background(FitRoomTheme.background.ignoresSafeArea())
            .navigationTitle(angle.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { previewAngle = nil }
                }
            }
        }
    }

    // MARK: - 动作

    private func openPicker(for angle: TryOn2DViewAngle) {
        pendingAngle = angle
        singleItem = nil
        showingSinglePicker = true
    }

    private func loadSingle(_ item: PhotosPickerItem, into angle: TryOn2DViewAngle) {
        loadingAngle = angle
        errorText = nil
        Task {
            var data: Data?
            if let loaded = try? await item.loadTransferable(type: Data.self) {
                data = Self.downsampled(loaded)
            }
            await MainActor.run {
                loadingAngle = nil
                guard let data else {
                    errorText = "这张图读不出来，换一张试试"
                    return
                }
                if let used = slots.first(where: { $0.value.data == data })?.key, used != angle {
                    errorText = "这张已经在「\(used.title)」了"
                    return
                }
                slots[angle] = ImportImage(fileName: "\(angle.fileName).jpg", data: data, angle: angle)
            }
        }
    }

    private func loadBatch(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        loadingAngle = .front
        errorText = nil
        Task {
            var loaded: [ImportImage] = []
            for (index, item) in items.enumerated() {
                if let raw = try? await item.loadTransferable(type: Data.self) {
                    loaded.append(ImportImage(fileName: "photo-\(index + 1).jpg", data: Self.downsampled(raw), angle: nil))
                }
            }
            await MainActor.run {
                loadingAngle = nil
                guard !loaded.isEmpty else {
                    errorText = "这些图读不出来，换几张试试"
                    return
                }
                let assigned = AngleAssigner.assign(fileNames: loaded.map(\.fileName))
                for (index, angle) in assigned.enumerated() {
                    guard let angle, mode.angles.contains(angle), slots[angle] == nil else { continue }
                    slots[angle] = ImportImage(fileName: loaded[index].fileName, data: loaded[index].data, angle: angle)
                }
                batchItems = []
            }
        }
    }

    private func save() {
        let images = slots.values.compactMap { image -> ImportImage? in
            guard let angle = image.angle else { return nil }
            return image
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let draft = ImportDraft(
            kind: mode.kind,
            slot: mode == .garment ? slot : nil,
            name: trimmed.isEmpty ? mode.defaultName : trimmed,
            detail: mode == .avatar ? "我的录入 · 整人" : "我的录入 · 单品",
            images: images
        )
        do {
            let item = try ItemImporter().save(draft)
            onImported(item)
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }

    /// 长边压到 2048 再入库：相册原图动辄 12MP，手机会白白吃内存，也不该把原图写进库
    static func downsampled(_ data: Data, maxPixel: CGFloat = 2048) -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return data }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return data
        }
        return UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.9) ?? data
    }
}

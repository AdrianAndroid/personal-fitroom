import PhotosUI
import SwiftUI

/// 导入向导：把已有的多方位图片导进应用。
///
/// 四步：选类型 → 选图 → 分配方位 → 命名落库。不做拍照、不做抠图——
/// 这一版的目标是「把现成的图按方位收进来」，链路跑顺了再加采集。
struct ImportWizardView: View {
    enum Step: Int, CaseIterable {
        case type, pick, assign, detail

        var title: String {
            switch self {
            case .type: "导入什么"
            case .pick: "选图"
            case .assign: "分配方位"
            case .detail: "命名与保存"
            }
        }
    }

    /// 打开时可以直接落在「我的人像」
    var initialKind: WardrobeKind = .garment
    var onImported: (WardrobeItem) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss

    @State private var step: Step = .type
    @State private var kind: WardrobeKind = .garment
    @State private var slot: GarmentSlot = .top
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var images: [ImportImage] = []
    @State private var name = ""
    @State private var colorID = "paper"
    @State private var errorText: String?
    @State private var loading = false

    private var pickedImages: [ImportImage] { images.filter { $0.angle != nil } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                stepBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch step {
                        case .type: typeStep
                        case .pick: pickStep
                        case .assign: assignStep
                        case .detail: detailStep
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 120)
                }
            }
            .background(FitRoomTheme.background.ignoresSafeArea())
            .navigationTitle("导入图片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { footer }
        }
        .onAppear { kind = initialKind }
    }

    // MARK: - 进度条

    private var stepBar: some View {
        HStack(spacing: 6) {
            ForEach(Step.allCases, id: \.rawValue) { item in
                VStack(spacing: 4) {
                    Capsule()
                        .fill(item.rawValue <= step.rawValue ? FitRoomTheme.accent : FitRoomTheme.ink.opacity(0.12))
                        .frame(height: 3)
                    Text(item.title)
                        .font(.system(size: 10, weight: item == step ? .semibold : .regular))
                        .foregroundStyle(item == step ? FitRoomTheme.ink : FitRoomTheme.secondary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: - 第 1 步：类型

    private var typeStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            typeCard(kind: .avatar, title: "我的人像", subtitle: "同一个人的整人图，1–8 个方位。会成为「穿衣服的底」", symbol: "person.crop.rectangle")
            typeCard(kind: .garment, title: "我的衣服", subtitle: "平铺 / 商品图，一般正面 + 背面。进衣橱，暂不能穿到身上", symbol: "tshirt.fill")

            typeCard(kind: .look, title: "一套造型", subtitle: "已经穿好的一整套整人图，1–8 个方位。进「搭配 · 我的造型」", symbol: "square.stack.3d.up.fill")
        }
    }

    private func typeCard(kind target: WardrobeKind, title: String, subtitle: String, symbol: String) -> some View {
        Button {
            kind = target
            step = .pick
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(FitRoomTheme.ink)
                    .frame(width: 46, height: 46)
                    .background(FitRoomTheme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(FitRoomTheme.ink)
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(FitRoomTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(FitRoomTheme.secondary.opacity(0.7))
            }
            .padding(12)
            .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(FitRoomTheme.ink.opacity(0.06))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(typeIdentifier(target))
    }

    private func typeIdentifier(_ kind: WardrobeKind) -> String {
        switch kind {
        case .avatar: "importTypeAvatar"
        case .look: "importTypeLook"
        case .garment, .accessory: "importTypeGarment"
        }
    }

    // MARK: - 第 2 步：选图

    private var pickStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(pickTitle)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(FitRoomTheme.ink)
            Text("最多 8 张：正面、左前45、正左、后左45、正背、后右45、正右、右前45。\n只有一张也能导，之后可以再补方位。")
                .font(.system(size: 11.5))
                .foregroundStyle(FitRoomTheme.secondary)

            PhotosPicker(
                selection: $pickerItems,
                maxSelectionCount: 8,
                matching: .images
            ) {
                HStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled")
                    Text(images.isEmpty ? "从相册选择" : "已选 \(images.count) 张，重新选择")
                        .font(.system(size: 13.5, weight: .semibold))
                }
                .foregroundStyle(FitRoomTheme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(FitRoomTheme.ink.opacity(0.08))
                )
            }
            .accessibilityIdentifier("importPickPhotos")

            if loading {
                ProgressView().padding(.top, 6)
            }

            if !images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(images) { image in
                            thumbnail(image)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            if let errorText {
                Text(errorText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.red)
            }
        }
        .onChange(of: pickerItems) { _, newValue in
            load(newValue)
        }
    }

    private func thumbnail(_ image: ImportImage) -> some View {
        VStack(spacing: 4) {
            if let ui = UIImage(data: image.data) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 78, height: 104)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(FitRoomTheme.ink.opacity(0.06))
                    .frame(width: 78, height: 104)
            }
            Text(image.angle?.shortTitle ?? "未使用")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(image.angle == nil ? FitRoomTheme.secondary : FitRoomTheme.ink)
        }
    }

    private var pickTitle: String {
        switch kind {
        case .avatar: "选这个人的整人图"
        case .look: "选这套造型的整人图"
        case .garment, .accessory: "选这件衣服的平铺图"
        }
    }

    // MARK: - 第 3 步：分配方位

    private var assignStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("点图上的方位标签改；猜错的改一下就正确了。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(FitRoomTheme.secondary)
                Spacer(minLength: 6)
                Button("重新猜") { autoAssign() }
                    .font(.system(size: 11.5, weight: .semibold))
                    .accessibilityIdentifier("importAssignRetry")
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
                ForEach(images.indices, id: \.self) { index in
                    angleTile(index: index)
                }
            }

            Text("已分配 \(pickedImages.count) 张，缺的方位以后可以再补。")
                .font(.system(size: 11))
                .foregroundStyle(FitRoomTheme.secondary)
        }
    }

    private func angleTile(index: Int) -> some View {
        let image = images[index]
        return VStack(spacing: 6) {
            if let ui = UIImage(data: image.data) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 120)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if image.angle == nil {
                            Text("不导入")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(.black.opacity(0.5), in: Capsule())
                                .padding(5)
                        }
                    }
            }

            Menu {
                Button("不导入") { images[index].angle = nil }
                Divider()
                ForEach(TryOn2DViewAngle.allCases) { angle in
                    Button(angle.title) { images[index].angle = angle }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(image.angle?.title ?? "未使用")
                        .font(.system(size: 11, weight: .semibold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(FitRoomTheme.ink)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(FitRoomTheme.surface, in: Capsule())
            }
            .accessibilityIdentifier("importAngle_\(index)")
        }
    }

    // MARK: - 第 4 步：命名

    private var detailStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("名称").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(FitRoomTheme.secondary)
                TextField(kind == .avatar ? "例如：我" : "例如：蓝色衬衫", text: $name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                    .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityIdentifier("importName")
            }

            if kind == .garment || kind == .accessory {
                VStack(alignment: .leading, spacing: 6) {
                    Text("类别").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(FitRoomTheme.secondary)
                    Picker("类别", selection: $slot) {
                        ForEach(GarmentSlot.allCases) { slot in
                            Text(slot.displayName).tag(slot)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("importSlot")
                }
            }

            if let errorText {
                Text(errorText).font(.system(size: 11.5)).foregroundStyle(.red)
            }

            Text(detailHint)
                .font(.system(size: 11))
                .foregroundStyle(FitRoomTheme.secondary)
        }
    }

    private var detailHint: String {
        switch kind {
        case .avatar: "导入后会出现在「我的人像」里，可以在试穿页切换成自己。"
        case .look: "导入后进「搭配 · 我的造型」，8 个方位可翻看、存相册；暂不反推单品配方。"
        case .garment, .accessory: "导入后进衣橱，能和内置单品一起被选中；穿着效果还要等分层合成或生成。"
        }
    }

    // MARK: - 底部按钮

    private var footer: some View {
        HStack(spacing: 10) {
            if step != .type {
                Button {
                    back()
                } label: {
                    Text("上一步")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(FitRoomTheme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("importBack")
            }

            if step == .detail {
                Button {
                    save()
                } label: {
                    Text("保存到我的库")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(FitRoomTheme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("importSave")
            } else if step != .type {
                Button {
                    next()
                } label: {
                    Text("下一步")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(canAdvance ? FitRoomTheme.accent : FitRoomTheme.ink.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!canAdvance)
                .accessibilityIdentifier("importNext")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private var canAdvance: Bool {
        switch step {
        case .type: true
        case .pick: !pickedImages.isEmpty
        case .assign: !pickedImages.isEmpty
        case .detail: !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    // MARK: - 动作

    private func next() {
        switch step {
        case .type: step = .pick
        case .pick:
            autoAssign()
            step = .assign
        case .assign: step = .detail
        case .detail: break
        }
    }

    private func back() {
        switch step {
        case .type: break
        case .pick: step = .type
        case .assign: step = .pick
        case .detail: step = .assign
        }
    }

    private func autoAssign() {
        let assigned = AngleAssigner.assign(fileNames: images.map(\.fileName))
        for index in images.indices {
            images[index].angle = assigned[index]
        }
    }

    private func load(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else {
            images = []
            return
        }
        loading = true
        errorText = nil
        Task {
            var loaded: [ImportImage] = []
            for (index, item) in items.enumerated() {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    loaded.append(ImportImage(fileName: "photo-\(index + 1).jpg", data: data, angle: nil))
                }
            }
            await MainActor.run {
                images = loaded
                let assigned = AngleAssigner.assign(fileNames: loaded.map(\.fileName))
                for index in images.indices {
                    images[index].angle = assigned[index]
                }
                loading = false
                if loaded.isEmpty { errorText = "这些图读不出来，换几张试试" }
            }
        }
    }

    private func save() {
        do {
            let draft = ImportDraft(
                kind: kind,
                slot: kind == .garment || kind == .accessory ? slot : nil,
                name: name,
                detail: kind == .look ? "我的录入 · 造型" : (kind == .avatar ? "我的录入 · 整人" : "我的录入 · 单品"),
                colorID: colorID,
                images: images
            )
            let item = try ItemImporter().save(draft)
            onImported(item)
            dismiss()
        } catch {
            errorText = error.localizedDescription
            step = .detail
        }
    }
}

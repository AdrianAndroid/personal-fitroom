import SwiftUI

/// 2D 试穿：左边一张铺满的整图，右边一条固定窄栏；点栏位 → 从右向左滑出「全部栏目」浮层。
///
/// 这个页面只有四个固定块：顶部一条状态、画布卡、画布下方一排方位按钮、右侧窄栏。
/// 两个浮层（换衣、方位罗盘）都悬浮在界面上、互斥、点外部即收起。
struct TryOn2DView: View {
    @Bindable var model: StudioViewModel
    /// 交给 RootView 弹设置页：入口就在这条顶部状态栏的最右侧
    var onOpenSettings: () -> Void = {}
    /// 生成成功后切到「成品」Tab 直接显示刚保存的成品
    var onGenerated: (() -> Void)? = nil

    @State private var topID = ""
    @State private var bottomID = ""
    @State private var shoesID = ""
    /// 包 / 眼镜是可选项，nil 表示「不背 / 不戴」
    @State private var bagID: String?
    @State private var eyewearID: String?
    @State private var angle: TryOn2DViewAngle = .front
    @State private var showingPicker = false
    @State private var showingCompass = false
    @State private var dragOffset: CGFloat = 0
    @State private var savedNotice: String?
    /// 出图流程：空闲 / 生成中（进度 0–1）/ 失败
    @State private var phase: Phase = .idle
    /// 成品缓存写完 +1，用来触发画布重读磁盘
    @State private var cacheVersion = 0
    /// 每次出图 +1：换单品时旧请求的结果不能覆盖新画布
    @State private var generationToken = 0
    /// 刚出的这套图（8 方位）：画布优先用它，缓存读不到时不至于白出一趟
    @State private var resultImages: [TryOn2DViewAngle: UIImage] = [:]

    enum Phase: Equatable {
        case idle
        case generating(Double)
        case failed(String)
    }

    private var resolution: TryOn2DResolution {
        TryOn2DLibrary.resolve(
            top: topID,
            bottom: bottomID,
            shoes: shoesID,
            bag: bagID,
            eyewear: eyewearID,
            avatar: model.selectedAvatar?.id
        )
    }

    /// 选了「我的人像」时，画布先显示这个人自己的照片——此时不叠任何衣服
    private var userAvatar: WardrobeItem? {
        guard let avatar = model.selectedAvatar, avatar.source == .user else { return nil }
        return avatar
    }

    private var avatarImage: UIImage? {
        guard let userAvatar,
              let hit = ItemRepository.shared.imageURL(for: userAvatar, angle: angle) else { return nil }
        return UIImage(contentsOfFile: hit.url.path)
    }

    /// 这套单品的成品图（刚出的结果，或 `Caches/tryon/<本地签名>/` 里的缓存），没有就是 nil
    private var tryOnImage: UIImage? {
        _ = cacheVersion
        if let justGenerated = resultImages[angle] { return justGenerated }
        guard let folder = resolution.folder else { return nil }
        return TryOn2DLibrary.image(folder: folder, angle: angle)
    }

    /// 画布取值：成品优先；这套还没出图时才回退到「我的人像」原片。
    /// 反过来的话，只要录了人像，画布就永远被原片挡住，换装结果看不见。
    private var image: UIImage? {
        tryOnImage ?? avatarImage
    }

    private var comboTitle: String {
        if tryOnImage == nil, let userAvatar { return "\(userAvatar.name) · 未换装" }
        return comboTitleBase
    }

    private var comboTitleBase: String {
        let names = ([topID, bottomID, shoesID] + [bagID, eyewearID].compactMap { $0 })
            .filter { !$0.isEmpty }
            .compactMap { GarmentCatalog.asset(id: $0)?.name }
        return names.isEmpty ? "还没选单品" : names.joined(separator: " · ")
    }

    private var angleSubtitle: String {
        if case .generating = phase { return "生成中…" }
        if image == nil { return "点「生成」出图" }
        return angle.isFront ? "当前为正面" : "点击回正 · 长按选方位"
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            HStack(spacing: 10) {
                VStack(spacing: 8) {
                    canvasCard
                    angleBar
                }
                TryOnRail(rows: railRows, width: 62) { _ in
                    openPicker()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(FitRoomTheme.background.ignoresSafeArea())
        .overlay {
            SlideInPicker(isPresented: $showingPicker, title: "选择单品") {
                pickerSections
            }
        }
        .overlay {
            compassLayer
        }
        .onAppear {
            angle = model.settings.defaultAngle
            syncFromModel()
        }
        .onChange(of: model.currentOutfitID) { _, _ in syncFromModel() }
        .alert("已保存", isPresented: Binding(
            get: { savedNotice != nil },
            set: { if !$0 { savedNotice = nil } }
        )) {
            Button("好", role: .cancel) { savedNotice = nil }
        } message: {
            Text(savedNotice ?? "")
        }
    }

    // MARK: - 顶部状态

    private var header: some View {
        HStack(spacing: 8) {
            Button {
                generate()
            } label: {
                badge("sparkles")
            }
            .buttonStyle(.plain)
            .disabled(!canGenerate || isGenerating)
            .accessibilityIdentifier("tryOn2DGenerateTop")
            .accessibilityLabel("生成这套试穿图")

            Button {
                save()
            } label: {
                badge("square.and.arrow.down")
            }
            .buttonStyle(.plain)
            .disabled(image == nil)
            .accessibilityLabel("保存这套搭配到相册")

            if let image {
                ShareLink(item: Image(uiImage: image), preview: SharePreview(comboTitle, image: Image(uiImage: image))) {
                    badge("square.and.arrow.up")
                }
                .accessibilityLabel("分享这套搭配")
            }

            Button {
                saveOutfit()
            } label: {
                badge("square.stack.3d.up.fill")
            }
            .buttonStyle(.plain)
            .disabled(!resolution.isAvailable)
            .accessibilityLabel("存为搭配")

            Spacer(minLength: 8)

            Text(comboTitle)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(FitRoomTheme.ink)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(FitRoomTheme.surface, in: Capsule())

            Button {
                onOpenSettings()
            } label: {
                badge("gearshape.fill")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("openSettings")
            .accessibilityLabel("设置")
        }
        .frame(height: 34)
    }

    private func badge(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(FitRoomTheme.ink)
            .frame(width: 34, height: 34)
            .background(FitRoomTheme.surface, in: Circle())
            .overlay(Circle().stroke(FitRoomTheme.ink.opacity(0.08)))
    }

    // MARK: - 画布

    private var canvasCard: some View {
        GeometryReader { geometry in
            ZStack {
                Color.white
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        // 成品是 2:3 统一画幅、人物高度占 91%，两侧是空白：铺满（只裁空白边），
                        // 人像原片很窄就等比放进画布 —— 两种都按「高度」归一，
                        // 换装前后模特的高度与落位一致，不会一出图就「变小」
                        .aspectRatio(contentMode: tryOnImage == nil ? .fit : .fill)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                        .offset(x: dragOffset * 0.28)
                        .accessibilityIdentifier("tryOn2DImage")
                } else {
                    canvasPlaceholder
                }

                // 只有「这套还没出图、画布上摆的是人像原片」时才提示未换装
                if userAvatar != nil, tryOnImage == nil {
                    VStack {
                        HStack {
                            Text("我的人像 · 还没换装")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(FitRoomTheme.ink.opacity(0.75))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(.white.opacity(0.9), in: Capsule())
                                .accessibilityIdentifier("tryOn2DAvatarBadge")
                            Spacer(minLength: 0)
                        }
                        Spacer()
                    }
                    .padding(10)
                }

                // 生成中 / 生成失败：不管画布上现在有没有图都要看得见，否则「点了单品没反应」
                switch phase {
                case .generating(let value):
                    VStack {
                        Spacer()
                        VStack(spacing: 6) {
                            ProgressView(value: max(0.02, min(1, value)))
                                .progressViewStyle(.linear)
                                .tint(FitRoomTheme.accent)
                                .frame(width: 168)
                            Text("正在出图 \(Int(max(0.02, min(1, value)) * 100))%")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(FitRoomTheme.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.white.opacity(0.94), in: Capsule())
                        .padding(12)
                        .accessibilityIdentifier("tryOn2DGeneratingOverlay")
                    }
                case .failed(let message):
                    VStack {
                        Spacer()
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(FitRoomTheme.accent)
                            Text(message)
                                .font(.system(size: 10.5, weight: .medium))
                                .lineLimit(2)
                                .foregroundStyle(FitRoomTheme.ink.opacity(0.8))
                            Button("重试") { generate() }
                                .buttonStyle(.plain)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(FitRoomTheme.accent)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(.white.opacity(0.94), in: Capsule())
                        .padding(12)
                        .accessibilityIdentifier("tryOn2DFailedOverlay")
                    }
                case .idle:
                    EmptyView()
                }

                if model.settings.showStandInHints, let note = resolution.note, !note.isEmpty {
                    VStack {
                        Spacer()
                        HStack {
                            Text(note)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(FitRoomTheme.ink.opacity(0.7))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(.white.opacity(0.9), in: Capsule())
                                .lineLimit(2)
                                .accessibilityIdentifier("tryOn2DNote")
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Rectangle())
            .gesture(swipeGesture)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(FitRoomTheme.ink.opacity(0.06))
        )
    }

    /// 图上横滑：跟手 0.28 倍，松手吸附到最近方位，不做惯性连跳
    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                dragOffset = value.translation.width
            }
            .onEnded { value in
                let dx = value.translation.width
                dragOffset = 0
                if dx < -34 {
                    withAnimation(.easeInOut(duration: 0.16)) { angle = angle.next }
                } else if dx > 34 {
                    withAnimation(.easeInOut(duration: 0.16)) { angle = angle.previous }
                }
            }
    }

    // MARK: - 方位按钮（图下独立一条，不压图）

    private var angleBar: some View {
        HStack(spacing: 8) {
            angleStepButton(forward: false)
            angleCenterButton
            angleStepButton(forward: true)
        }
        .frame(height: 52)
    }

    private func angleStepButton(forward: Bool) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                angle = forward ? angle.next : angle.previous
            }
        } label: {
            HStack(spacing: 3) {
                if !forward {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(FitRoomTheme.secondary)
                }
                Text(forward ? "右切换" : "左切换")
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                if forward {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(FitRoomTheme.secondary)
                }
            }
            .foregroundStyle(FitRoomTheme.ink)
            .frame(width: 74, height: 52)
            .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(FitRoomTheme.ink.opacity(0.08))
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(forward ? "angleNext" : "anglePrev")
        .accessibilityLabel(forward ? "右切换方位" : "左切换方位")
    }

    /// 中间按钮同时是状态显示：点击回正、长按弹罗盘
    private var angleCenterButton: some View {
        VStack(spacing: 1) {
            Text(angle.title)
                .font(.system(size: 13.5, weight: .semibold))
            Text(angleSubtitle)
                .font(.system(size: 9.5))
                .foregroundStyle(FitRoomTheme.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(FitRoomTheme.ink)
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(FitRoomTheme.ink.opacity(0.08))
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.16)) { angle = .front }
        }
        .onLongPressGesture(minimumDuration: 0.35) {
            openCompass()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("angleCenter")
        .accessibilityLabel("当前方位 \(angle.title)，点击回正，长按选方位")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - 方位罗盘浮层

    @ViewBuilder
    private var compassLayer: some View {
        if showingCompass {
            ZStack(alignment: .bottom) {
                Color.black.opacity(0.14)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { closeCompass() }
                    .transition(.opacity)

                AngleCompass(folder: resolution.folder, current: angle) { picked in
                    angle = picked
                    closeCompass()
                }
                .padding(.bottom, 78)
                .transition(.scale(scale: 0.96, anchor: .bottom).combined(with: .opacity))
            }
        }
    }

    // MARK: - 右侧窄栏

    /// 只列真实录入过的槽位；缩略图取真实录入图，没有就不占位
    private var railRows: [RailButton] {
        [TryOn2DSlot.top, .bottom, .shoes, .bag, .eyewear].compactMap { slot in
            let options = TryOn2DLibrary.options(for: slot)
            guard !options.isEmpty else { return nil }
            guard let assetID = selectedID(for: slot) ?? options.first?.id else { return nil }
            return RailButton(
                id: slot.rawValue,
                title: slot.title,
                thumbnail: ItemRepository.shared.thumbnail(legacyID: assetID)
            )
        }
    }

    private func selectedID(for slot: TryOn2DSlot) -> String? {
        switch slot {
        case .top, .outerwear: topID.isEmpty ? nil : topID
        case .bottom: bottomID.isEmpty ? nil : bottomID
        case .shoes: shoesID.isEmpty ? nil : shoesID
        case .bag: bagID
        case .eyewear: eyewearID
        }
    }

    // MARK: - 浮层内容：全部栏目

    @ViewBuilder
    private var pickerSections: some View {
        Text("单品都来自我的相册录入；缺的先去衣橱左上角 ＋ 录入。选好后会自动出图，想重新出图点顶部 ✨。")
            .font(.system(size: 10.5))
            .foregroundStyle(FitRoomTheme.secondary)
            .padding(.bottom, 2)

        section(title: "上衣", slot: .top)
        section(title: "外套", slot: .outerwear)
        section(title: "下装", slot: .bottom)
        section(title: "鞋", slot: .shoes)
        section(title: "包", slot: .bag, clear: { clear(.bag) }, clearSelected: bagID == nil)
        section(title: "眼镜", slot: .eyewear, clear: { clear(.eyewear) }, clearSelected: eyewearID == nil)
    }

    private func section(
        title: String,
        slot: TryOn2DSlot,
        clear: (() -> Void)? = nil,
        clearSelected: Bool = false
    ) -> some View {
        let options = TryOn2DLibrary.options(for: slot)
        return PickerSection(title: "\(title) \(options.count)") {
            if let clear {
                optionalTile(slot: slot, isSelected: clearSelected, action: clear)
            }
            if options.isEmpty {
                Text("还没有录入\(slot.title)，去衣橱左上角 ＋ 加一件。")
                    .font(.system(size: 11))
                    .foregroundStyle(FitRoomTheme.secondary.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .gridCellColumns(3)
            } else {
                ForEach(options) { asset in
                    pickerTile(asset: asset, isSelected: isSelected(asset.id, in: slot), slot: slot)
                }
            }
        }
    }

    private func isSelected(_ id: String, in slot: TryOn2DSlot) -> Bool {
        switch slot {
        case .top, .outerwear: topID == id
        case .bottom: bottomID == id
        case .shoes: shoesID == id
        case .bag: bagID == id
        case .eyewear: eyewearID == id
        }
    }

    /// 「不背 / 不戴」格
    private func optionalTile(slot: TryOn2DSlot, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            closePicker()
        } label: {
            GarmentTile(
                title: slot.clearTitle ?? "不选",
                isSelected: isSelected,
                removalStyle: true
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tryOn2DClear-\(slot.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func pickerTile(asset: GarmentAsset, isSelected: Bool, slot: TryOn2DSlot) -> some View {
        Button {
            select(asset, for: slot)
            closePicker()
        } label: {
            GarmentTile(asset: asset, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tryOn2DItem-\(asset.id)")
        .accessibilityLabel(asset.name)
        .accessibilityValue(slot.rawValue) // 给自动化：一眼看出这块属于上衣还是下装
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - 空态：给动作，不给一句干话

    @ViewBuilder
    private var canvasPlaceholder: some View {
        switch phase {
        case .generating(let value):
            VStack(spacing: 10) {
                ProgressView(value: max(0.02, min(1, value)))
                    .progressViewStyle(.linear)
                    .tint(FitRoomTheme.accent)
                    .frame(width: 150)
                Text("正在出图 \(Int(max(0.02, value) * 100))%")
                    .font(.footnote.weight(.medium))
                Text("服务按编号回放，通常 2–5 秒")
                    .font(.system(size: 10.5))
                Button("取消") { cancelGeneration() }
                    .font(.footnote)
                    .padding(.top, 2)
            }
            .foregroundStyle(FitRoomTheme.secondary)
            .accessibilityIdentifier("tryOn2DGenerating")

        case .failed(let message):
            VStack(spacing: 9) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 24, weight: .light))
                Text(message)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(.horizontal, 22)
                Button {
                    generate()
                } label: {
                    Text("重试")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(FitRoomTheme.accentSoft, in: Capsule())
                        .foregroundStyle(FitRoomTheme.accent)
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(FitRoomTheme.secondary)
            .accessibilityIdentifier("tryOn2DFailed")

        case .idle:
            // 服务地址没填就别装没事发生：点单品不会发请求，只会一直看到人像原片
            if serviceMissing {
                VStack(spacing: 10) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 26, weight: .light))
                    Text("还没填试穿服务地址")
                        .font(.footnote.weight(.medium))
                    Text("填了才会把单品发给服务出图；不填就永远只有人像原片。")
                        .font(.system(size: 10.5))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                    Button {
                        onOpenSettings()
                    } label: {
                        Text("去设置里填")
                            .font(.system(size: 13.5, weight: .semibold))
                            .padding(.horizontal, 20)
                            .padding(.vertical, 9)
                            .background(FitRoomTheme.accent, in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tryOn2DNeedService")
                }
                .foregroundStyle(FitRoomTheme.secondary)
                .accessibilityIdentifier("tryOn2DMissing")
            } else {
                VStack(spacing: 10) {
                    Image(systemName: canGenerate ? "sparkles" : "tshirt")
                        .font(.system(size: 26, weight: .light))
                    Text(canGenerate ? "这套还没生成" : "先在衣橱选好上衣、下装和鞋")
                        .font(.footnote.weight(.medium))
                    if canGenerate {
                        Button {
                            generate()
                        } label: {
                            Text("生成试穿图")
                                .font(.system(size: 13.5, weight: .semibold))
                                .padding(.horizontal, 20)
                                .padding(.vertical, 9)
                                .background(FitRoomTheme.accent, in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("tryOn2DGenerate")
                    }
                }
                .foregroundStyle(FitRoomTheme.secondary)
                .accessibilityIdentifier("tryOn2DMissing")
            }
        }
    }

    /// 设置里没填服务地址（空串或格式不对）
    private var serviceMissing: Bool {
        TryOn2DService.baseURL(from: model.settings.serviceBaseURLRaw) == nil
    }

    // MARK: - 动作

    // MARK: - 生成

    private var isGenerating: Bool {
        if case .generating = phase { return true }
        return false
    }

    /// 请求里要发的三件必选 + 两件可选，全部换成沙盒里的真实条目
    private var selectedItems: [WardrobeItem] {
        let ids = [topID, bottomID, shoesID] + [bagID, eyewearID].compactMap { $0 }
        return ids.filter { !$0.isEmpty }.compactMap { ItemRepository.shared.item(legacyID: $0) }
    }

    private var canGenerate: Bool {
        model.selectedAvatar != nil && !topID.isEmpty && !bottomID.isEmpty && !shoesID.isEmpty
    }

    private func generate() {
        guard let avatar = model.selectedAvatar else {
            phase = .failed("先在衣橱里录入人像")
            return
        }
        guard !topID.isEmpty, !bottomID.isEmpty, !shoesID.isEmpty else {
            phase = .failed("上衣、下装、鞋都要先选一件")
            return
        }
        let items = selectedItems
        guard items.count >= 3 else {
            phase = .failed("选中的单品在库里找不到了，重新选一次")
            return
        }
        let base = model.settings.serviceBaseURLRaw
        generationToken += 1
        let token = generationToken
        phase = .generating(0.02)
        Task {
            do {
                let generated = try await TryOn2DService.shared.generate(
                    avatar: avatar,
                    garments: items,
                    baseURL: base
                ) { value in
                    Task { @MainActor in
                        guard token == generationToken else { return }
                        if case .generating = phase { phase = .generating(value) }
                    }
                }
                guard token == generationToken else { return }
                // 8 张图已经落在 Caches/tryon/<签名>/，画布直接读它；不再另存一份成品
                resultImages = generated.images
                cacheVersion += 1
                phase = .idle
                angle = .front
                onGenerated?()
            } catch {
                guard token == generationToken else { return }
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private func cancelGeneration() {
        // 让在途请求的结果作废，画布不再被它推着走
        generationToken += 1
        TryOn2DService.shared.cancel()
        phase = .idle
    }

    /// 换单品后：这套已经有成品就直接换图；没有就自动出一张，不用再点一次生成
    private func autoGenerateIfNeeded() {
        guard canGenerate, resolution.folder == nil else { return }
        // 没填服务地址时不自动发请求，免得每换一件都弹一次失败
        guard TryOn2DService.baseURL(from: model.settings.serviceBaseURLRaw) != nil else { return }
        generate()
    }

    private func openPicker() {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
            showingCompass = false
            showingPicker = true
        }
    }

    private func closePicker() {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.9)) {
            showingPicker = false
        }
    }

    private func openCompass() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) {
            showingPicker = false
            showingCompass = true
        }
    }

    private func closeCompass() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.92)) {
            showingCompass = false
        }
    }

    private func select(_ asset: GarmentAsset, for slot: TryOn2DSlot) {
        // 换了单品，上一套的结果不能再顶在画布上
        resultImages = [:]
        switch slot {
        case .top, .outerwear: topID = asset.id
        case .bottom: bottomID = asset.id
        case .shoes: shoesID = asset.id
        case .bag: bagID = asset.id
        case .eyewear: eyewearID = asset.id
        }
        // 同步给 StudioViewModel：衣橱、搭配两头看到的是同一套
        model.select(asset)
        // 上装和外套是同一个维度，选了一个就把另一个清掉，避免搭配里同时挂着两件
        switch slot {
        case .top: model.remove(.outerwear)
        case .outerwear: model.remove(.top)
        default: break
        }
        autoGenerateIfNeeded()
    }

    private func clear(_ slot: TryOn2DSlot) {
        switch slot {
        case .bag: bagID = nil
        case .eyewear: eyewearID = nil
        default: return
        }
        resultImages = [:]
        model.remove(slot.garmentSlot)
        autoGenerateIfNeeded()
    }

    /// 从 StudioViewModel 回读当前搭配（打开「搭配」里的一条、或在衣橱里换了衣服）
    private func syncFromModel() {
        let wornTop = model.selection(for: .outerwear)?.assetID ?? model.selection(for: .top)?.assetID
        if let wornTop, GarmentCatalog.asset(id: wornTop) != nil {
            topID = wornTop
        }
        if let id = model.selection(for: .bottom)?.assetID, GarmentCatalog.asset(id: id) != nil {
            bottomID = id
        }
        if let id = model.selection(for: .shoes)?.assetID, GarmentCatalog.asset(id: id) != nil {
            shoesID = id
        }
        bagID = model.selection(for: .bag)?.assetID
        eyewearID = model.selection(for: .eyewear)?.assetID
        resultImages = [:]
    }

    private func saveOutfit() {
        let name = comboTitle
        guard !name.isEmpty else { return }
        model.saveSelectionAsOutfit(name: name)
        savedNotice = "已存为搭配「\(name)」。"
    }

    private func save() {
        guard let image else {
            savedNotice = "这套组合还没有图，无法保存。"
            return
        }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        savedNotice = "已写入相册「最近项目」。"
    }
}

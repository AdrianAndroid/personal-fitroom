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
    /// 点「复制诊断」是否真的复制到了内容（没日志时给个提示，别假装成功）
    @State private var copiedDiagnostics = false
    /// 成品缓存写完 +1，用来触发画布重读磁盘
    @State private var cacheVersion = 0
    /// 每次出图 +1：换单品时旧请求的结果不能覆盖新画布
    @State private var generationToken = 0
    /// 刚出的这套图（8 方位）：画布优先用它，落盘读不到时不至于白出一趟
    @State private var resultImages: [TryOn2DViewAngle: UIImage] = [:]
    /// 上一套图：切组合时继续当过渡底图，绝不回退到人像原片
    @State private var lastShownImage: UIImage?
    /// 上一套图对应的方位（切回来时还能对上）
    @State private var lastShownAngle: TryOn2DViewAngle = .front
    /// 自动出图已经试过的组合签名（防切 Tab 反复请求）
    @State private var autoTried: Set<String> = []
    /// 生成中的全屏进度（RootView 读到就盖住整屏，含 Tab 栏）
    @Environment(GenerationCenter.self) private var generation

    enum Phase: Equatable {
        case idle
        case generating(Double)
        case failed(String)
    }

    /// 当前选择对应的组合签名（人像 + 五件单品，归一到真实 id）
    private var currentSignature: String {
        TryOn2DLibrary.signature(
            top: topID,
            bottom: bottomID,
            shoes: shoesID,
            bag: bagID,
            eyewear: eyewearID,
            avatar: model.selectedAvatar?.id
        )
    }

    /// 这套选择已经出过图的那条记录（旧版迁入的历史成品不参与命中）
    private var matchedResult: SavedResult? {
        model.result(matchingSignature: currentSignature)
    }

    private var resolution: TryOn2DResolution {
        guard let record = matchedResult else { return .missing }
        return TryOn2DResolution(folder: record.id.uuidString, note: nil, exact: true)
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

    /// 这套单品的成品图（刚出的结果，或 `Results/<记录 id>/` 里的成品），没有就是 nil
    private var tryOnImage: UIImage? {
        _ = cacheVersion
        if let justGenerated = resultImages[angle] { return justGenerated }
        guard let record = matchedResult else { return nil }
        return ResultStore.image(id: record.id, angle: angle)
    }

    /// 画布取值：当前这套成品 → 上一套过渡图 → 我的人像原片。
    /// 切组合时保留上一套并加角标，绝不回到裸体人像；只有第一次还没出过图才显示原片。
    private var image: UIImage? {
        tryOnImage ?? lastShownImage ?? avatarImage
    }

    /// 保存/分享只认「当前这套」：过渡图不许被当成成品存出去
    private var exportableImage: UIImage? {
        tryOnImage
    }

    /// 正在把「上一套」换成「这一套」
    private var showsTransition: Bool {
        tryOnImage == nil && lastShownImage != nil && isGenerating
    }

    private var comboTitle: String {
        if tryOnImage == nil, let userAvatar { return "\(userAvatar.name) · 未换装" }
        return comboTitleBase
    }

    private var comboTitleBase: String {
        let ids = ([topID, bottomID, shoesID] + [bagID, eyewearID].compactMap { $0 })
            .filter { !$0.isEmpty }
        let names = ids.compactMap { ItemRepository.shared.item(legacyID: $0)?.name }
        return names.isEmpty ? "还没选单品" : SavedResult.title(names: names)
    }

    /// 记录里要存的「槽位 → 本机素材 id」
    private var garmentMap: [String: String] {
        var map: [String: String] = [:]
        func put(_ slot: TryOn2DSlot, _ raw: String?) {
            guard let raw, !raw.isEmpty else { return }
            map[slot.garmentSlot.rawValue] = TryOn2DLibrary.realID(raw) ?? raw
        }
        put(.top, topID)
        put(.bottom, bottomID)
        put(.shoes, shoesID)
        put(.bag, bagID)
        put(.eyewear, eyewearID)
        return map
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
            // 进页面就这套选择：库里已有成品直接显示，没有就自动出一张（不必再点生成）
            autoGenerateIfNeeded()
        }
        .onChange(of: model.currentOutfitID) { _, _ in syncFromModel() }
        // 遮罩上的「取消」按下后靠这个计数器叫停在途请求（闭包捕获会拿到旧状态，别用）
        .onChange(of: generation.cancelRequested) { _, _ in
            guard isGenerating else { return }
            cancelGeneration()
        }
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
            .disabled(exportableImage == nil)
            .accessibilityLabel("保存这套搭配到相册")

            if let image {
                ShareLink(item: Image(uiImage: exportableImage ?? image), preview: SharePreview(comboTitle, image: Image(uiImage: exportableImage ?? image))) {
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
                case .generating:
                    EmptyView()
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
                            Button(TryOnFailureText.retry) { generate() }
                                .buttonStyle(.plain)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(FitRoomTheme.accent)
                            Button(copiedDiagnostics ? TryOnFailureText.copiedDiagnostics : TryOnFailureText.copyDiagnostics) {
                                copiedDiagnostics = TryOnDiagnostics.copyToPasteboard()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(FitRoomTheme.secondary)
                            .accessibilityIdentifier("tryOn2DCopyDiagnostics")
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

                // 画布右上角：当前组合已有成品才出现（素材被删、没配地址也照常可点，点了给原因）
                if matchedResult != nil {
                    VStack {
                        HStack {
                            Spacer(minLength: 0)
                            Button {
                                regenerate()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 10, weight: .semibold))
                                    Text("重新生成")
                                        .font(.system(size: 10.5, weight: .semibold))
                                }
                                .foregroundStyle(FitRoomTheme.ink)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(.white.opacity(0.92), in: Capsule())
                                .overlay(Capsule().stroke(FitRoomTheme.ink.opacity(0.08)))
                            }
                            .buttonStyle(.plain)
                            .disabled(isGenerating || !canGenerate)
                            .accessibilityIdentifier("tryOn2DRegenerate")
                            .accessibilityLabel("重新生成这套图")
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                }

                // 切换过渡：上一套还在，新的正在换上来
                if showsTransition {
                    VStack {
                        HStack {
                            Text("上一套 · 正在换成这套")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(FitRoomTheme.ink.opacity(0.75))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(.white.opacity(0.9), in: Capsule())
                                .accessibilityIdentifier("tryOn2DTransitionBadge")
                            Spacer(minLength: 0)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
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
                    Text(TryOnFailureText.retry)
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
                    Text(TryOnFailureText.serviceMissingCanvas)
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
        // 没配地址也照常可点：给了明确原因，不静默失败
        guard TryOn2DService.baseURL(from: model.settings.serviceBaseURLRaw) != nil else {
            phase = .failed(TryOnFailureText.serviceMissing)
            return
        }
        let base = model.settings.serviceBaseURLRaw
        let title = comboTitleBase
        let avatarID = avatar.id
        let garments = garmentMap

        generationToken += 1
        let token = generationToken
        phase = .generating(0.02)
        generation.begin(title: title)
        TryOnDiagnostics.log("开始生成 title=\(title) base=\(base) 单品=\(garments.values.sorted().joined(separator: ","))")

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
                        generation.update(progress: value)
                    }
                }
                guard token == generationToken else {
                    TryOnDiagnostics.log("丢弃迟到响应（已切组合或已取消） title=\(title)")
                    return
                }
                // 落成品：同组合已有记录就覆盖它（旧图删掉），没有就新建一条
                let saved = try model.saveResult(
                    signature: generated.signature,
                    title: title,
                    avatarID: avatarID,
                    garments: garments,
                    images: generated.images
                )
                TryOnDiagnostics.log("成功 记录=\(saved.id) 图=\(generated.images.count) 张 签名=\(generated.signature)")
                resultImages = generated.images
                lastShownImage = nil
                cacheVersion += 1
                phase = .idle
                generation.end()
                angle = .front
            } catch {
                guard token == generationToken else { return }
                TryOnDiagnostics.log("失败 \(error.localizedDescription) title=\(title) base=\(base)")
                phase = .failed(error.localizedDescription)
                generation.end()
            }
        }
    }

    /// 取消在途请求：迟到响应靠 token 作废，不落盘、不弹失败、不显示
    /// 把「画布上现在这套」收成过渡底图（切组合时继续显示，不回退原片）
    private func captureLastShown() {
        if let shown = tryOnImage {
            lastShownImage = shown
            lastShownAngle = angle
        }
    }

    /// 画布右上角「重新生成」：覆盖这条记录里的 8 张图，记录 id 不变、时间更新
    private func regenerate() {
        generate()
    }

    private func cancelGeneration(reason: String = "用户取消") {
        generationToken += 1
        TryOn2DService.shared.cancel()
        phase = .idle
        generation.end()
        TryOnDiagnostics.log("\(reason)：作废在途请求（迟到响应丢弃）")
    }

    /// 换单品后：这套已经有成品就直接换图；没有就自动出一张，不用再点一次生成
    private func autoGenerateIfNeeded() {
        guard canGenerate, matchedResult == nil else { return }
        // 没填服务地址时不自动发请求，免得每换一件都弹一次失败
        guard TryOn2DService.baseURL(from: model.settings.serviceBaseURLRaw) != nil else { return }
        // 同一套组合自动只试一次：失败过就等用户点「重试」，别在切 Tab 时反复打服务
        guard !autoTried.contains(currentSignature) else { return }
        autoTried.insert(currentSignature)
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
        // 换单品：先把当前这套收成过渡底图，再取消在途请求（只留最新一套）
        captureLastShown()
        resultImages = [:]
        cancelGeneration(reason: "换单品 · 隐式取消")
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
        guard let image = exportableImage else {
            savedNotice = "这套组合还没有成品图，无法保存。"
            return
        }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        savedNotice = "已写入相册「最近项目」。"
    }
}

import SwiftUI

/// 2D 试穿：左边一张铺满的整图，右边一条固定窄栏；点栏位 → 从右向左滑出「全部栏目」浮层。
///
/// 这个页面只有四个固定块：顶部一条状态、画布卡、画布下方一排方位按钮、右侧窄栏。
/// 两个浮层（换衣、方位罗盘）都悬浮在界面上、互斥、点外部即收起。
struct TryOn2DView: View {
    @Bindable var model: StudioViewModel
    /// 交给 RootView 弹设置页：入口就在这条顶部状态栏的最右侧
    var onOpenSettings: () -> Void = {}

    @State private var topID = "top_gray_tshirt"
    @State private var bottomID = "bottom_jeans"
    @State private var shoesID = "shoes_af1"
    /// 包 / 眼镜是可选项，nil 表示「不背 / 不戴」
    @State private var bagID: String?
    @State private var eyewearID: String?
    @State private var angle: TryOn2DViewAngle = .front
    @State private var showingPicker = false
    @State private var showingCompass = false
    /// 选择器是否只列「能直接出图」的单品。改成读写设置：在设置页和浮层里改的是同一个值，
    /// 关掉之后会记住，不再每次进 App 都回到默认。
    private var onlyCompatible: Bool { model.settings.onlyCompatibleByDefault }
    @State private var dragOffset: CGFloat = 0
    @State private var savedNotice: String?

    private var resolution: TryOn2DResolution {
        TryOn2DLibrary.resolve(
            top: topID,
            bottom: bottomID,
            shoes: shoesID,
            bag: bagID,
            eyewear: eyewearID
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

    private var image: UIImage? {
        if let avatarImage { return avatarImage }
        guard let folder = resolution.folder else { return nil }
        return TryOn2DLibrary.image(folder: folder, angle: angle)
    }

    private var comboTitle: String {
        if let userAvatar { return "\(userAvatar.name) · 未换装" }
        return comboTitleBase
    }

    private var comboTitleBase: String {
        ([topID, bottomID, shoesID] + [bagID, eyewearID].compactMap { $0 })
            .compactMap { GarmentCatalog.asset(id: $0)?.name }
            .joined(separator: " · ")
    }

    private var angleSubtitle: String {
        if !TryOn2DLibrary.hasAngleImages { return "未同步八方位图" }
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
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                        .offset(x: dragOffset * 0.28)
                        .accessibilityIdentifier("tryOn2DImage")
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.system(size: 26, weight: .light))
                        Text("这套组合还没有生成")
                            .font(.footnote.weight(.medium))
                    }
                    .foregroundStyle(FitRoomTheme.secondary)
                    .accessibilityIdentifier("tryOn2DMissing")
                }

                if userAvatar != nil {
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

    private var railRows: [RailButton] {
        [
            RailButton(id: TryOn2DSlot.top.rawValue, title: "上衣", symbolName: "tshirt.fill", thumbnailTextureID: thumb(currentTopID)),
            RailButton(id: TryOn2DSlot.bottom.rawValue, title: "下装", symbolName: "figure.stand", thumbnailTextureID: thumb(bottomID)),
            RailButton(id: TryOn2DSlot.shoes.rawValue, title: "鞋", symbolName: "shoe.fill", thumbnailTextureID: thumb(shoesID)),
            RailButton(id: TryOn2DSlot.bag.rawValue, title: "包", symbolName: "bag.fill", thumbnailTextureID: bagID.flatMap(thumb)),
            RailButton(id: TryOn2DSlot.eyewear.rawValue, title: "眼镜", symbolName: "eyeglasses", thumbnailTextureID: eyewearID.flatMap(thumb))
        ]
    }

    /// 选了外套时，上衣栏的缩略图仍然显示外套那件（用户看到的就是身上这件）
    private var currentTopID: String { topID }

    private func thumb(_ assetID: String) -> String? {
        GarmentCatalog.asset(id: assetID)?.textureID
    }

    // MARK: - 浮层内容：全部栏目

    @ViewBuilder
    private var pickerSections: some View {
        VStack(alignment: .leading, spacing: 5) {
            Toggle(isOn: Binding(
                get: { model.settings.onlyCompatibleByDefault },
                set: { model.setOnlyCompatibleByDefault($0) }
            )) {
                Text("只看能直接出图的搭配")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(FitRoomTheme.ink)
            }
            .toggleStyle(.switch)
            .tint(FitRoomTheme.accent)
            .accessibilityIdentifier("tryOn2DOnlyCompatible")

            Text(onlyCompatible
                 ? "只列在这套搭配下能实拍出图的；包和眼镜单独算，不会锁死衣服。"
                 : "全部单品都在，随便选；没有这套的实拍时会退回最接近的一张，并在画布上标注替身。")
                .font(.system(size: 10.5))
                .foregroundStyle(FitRoomTheme.secondary)
        }
        .padding(.bottom, 2)

        section(title: "上衣", slot: .top)
        section(title: "外套（内搭固定浅灰短袖）", slot: .outerwear)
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
        let options = visibleOptions(for: slot)
        let all = TryOn2DLibrary.options(for: slot)
        let header = onlyCompatible && options.count != all.count ? "\(title) \(options.count)/\(all.count)" : "\(title) \(all.count)"
        return PickerSection(title: header) {
            if let clear {
                optionalTile(slot: slot, isSelected: clearSelected, action: clear)
            }
            if options.isEmpty {
                Text("这套搭配下没有能直接出图的\(slot.title)，关掉上面的开关可以看到替身图。")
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

    /// 关掉过滤时全部给；开着时只留「选中后能直接出图」的，外加当前已选的那件（避免看不见自己的选择）
    private func visibleOptions(for slot: TryOn2DSlot) -> [GarmentAsset] {
        let all = TryOn2DLibrary.options(for: slot)
        guard onlyCompatible else { return all }
        return all.filter { asset in
            isSelected(asset.id, in: slot) || isExact(choosing: asset.id, in: slot)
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

    /// 把候选代进当前搭配，看能不能直接出图（没有任何替身）
    ///
    /// 判断衣服类槽位时刻意忽略已选的包/眼镜：配件的实拍本来就少（只在 牛仔裤 + 白 AF1 上有），
    /// 如果算进去，戴一副眼镜就会把上衣、下装、鞋全部锁成只剩当前这一件——那正是「只有一个选项」的成因。
    /// 包和眼镜则各自只看「自己有没有图」，不因为对方被选上而消失。
    private func isExact(choosing id: String, in slot: TryOn2DSlot) -> Bool {
        switch slot {
        case .top, .outerwear:
            TryOn2DLibrary.isExact(top: id, bottom: bottomID, shoes: shoesID, bag: nil, eyewear: nil)
        case .bottom:
            TryOn2DLibrary.isExact(top: topID, bottom: id, shoes: shoesID, bag: nil, eyewear: nil)
        case .shoes:
            TryOn2DLibrary.isExact(top: topID, bottom: bottomID, shoes: id, bag: nil, eyewear: nil)
        case .bag:
            TryOn2DLibrary.hasAnyImage(bag: id)
        case .eyewear:
            TryOn2DLibrary.hasAnyImage(eyewear: id)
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
                symbolName: slot.clearSymbol,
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
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - 动作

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
    }

    private func clear(_ slot: TryOn2DSlot) {
        switch slot {
        case .bag: bagID = nil
        case .eyewear: eyewearID = nil
        default: return
        }
        model.remove(slot.garmentSlot)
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
    }

    private func saveOutfit() {
        let name = comboTitle
        guard !name.isEmpty else { return }
        model.saveSelectionAsOutfit(name: name)
        savedNotice = "已存为搭配「\(name)」，到「搭配」页就能看到。"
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

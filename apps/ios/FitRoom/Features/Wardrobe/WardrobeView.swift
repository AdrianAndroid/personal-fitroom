import SwiftUI

/// 我的衣橱：和「试穿」同一套骨架——左边一张全幅单品大图，右边一条固定窄栏；
/// 点窄栏任一格 → 从右向左滑出「全部栏目」浮层，选中即穿上并换成大图。
///
/// 衣服也有全视图：大图取商品图集的整幅（左正右背），正面/背面可切。
struct WardrobeView: View {
    @Bindable var model: StudioViewModel
    @State private var focusedID: String?
    @State private var showingBack = false
    @State private var showingPicker = false
    @State private var showingAddOptions = false
    @State private var showingImport = false
    @State private var importKind: WardrobeKind = .garment
    /// 导入完成后 +1，用来触发整页重算（仓库每次都读磁盘）
    @State private var libraryVersion = 0

    private var focusedAsset: GarmentAsset {
        if let focusedID, let asset = GarmentCatalog.asset(id: focusedID) { return asset }
        if let worn = model.selection(for: .top), let asset = GarmentCatalog.asset(id: worn.assetID) {
            return asset
        }
        return GarmentCatalog.assets(for: .top).first ?? GarmentCatalog.all[0]
    }

    private var image: UIImage? {
        if focusedAsset.textureID.isEmpty {
            return userImage(focusedAsset, back: showingBack)
        }
        return GarmentTextures.side(focusedAsset.textureID, back: showingBack)
    }

    /// 我的录入：图在 `Library/` 里，按方位取；只有正面时背面也退到正面
    private func userImage(_ asset: GarmentAsset, back: Bool) -> UIImage? {
        guard let item = ItemRepository.shared.item(id: "user:" + asset.id) else { return nil }
        let angle: TryOn2DViewAngle = back ? .back : .front
        guard let hit = ItemRepository.shared.imageURL(for: item, angle: angle) else { return nil }
        return UIImage(contentsOfFile: hit.url.path)
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            HStack(spacing: 10) {
                VStack(spacing: 8) {
                    canvasCard
                    sideBar
                }
                TryOnRail(rows: railRows, width: 62) { row in
                    openPicker()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(FitRoomTheme.background.ignoresSafeArea())
        .overlay {
            SlideInPicker(isPresented: $showingPicker, title: "我的衣橱") {
                pickerSections
            }
        }
        .confirmationDialog("添加衣服", isPresented: $showingAddOptions, titleVisibility: .visible) {
            Button("从内置服装选择") { openPicker() }
            Button("导入图片（我的衣服）") {
                importKind = .garment
                showingImport = true
            }
            Button("导入我的人像") {
                importKind = .avatar
                showingImport = true
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("内置单品只是测试种子；导入的图片会存进「我的库」。")
        }
        .sheet(isPresented: $showingImport) {
            ImportWizardView(initialKind: importKind) { _ in
                libraryVersion += 1
            }
        }
    }

    // MARK: - 顶部状态

    private var header: some View {
        HStack(spacing: 8) {
            Button {
                showingAddOptions = true
            } label: {
                badge("plus")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("wardrobeAdd")
            .accessibilityLabel("添加衣服")

            if let worn = model.selection(for: focusedAsset.slot)?.assetID, worn == focusedAsset.id {
                Text("当前穿着")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(FitRoomTheme.accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(FitRoomTheme.accentSoft, in: Capsule())
            }

            Spacer(minLength: 8)

            Text("\(focusedAsset.name) · \(focusedAsset.slot.displayName)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(FitRoomTheme.ink)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(FitRoomTheme.surface, in: Capsule())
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

    // MARK: - 大图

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
                        .accessibilityIdentifier("wardrobeImage")
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: focusedAsset.slot.symbolName)
                            .font(.system(size: 30, weight: .ultraLight))
                        Text("这件还没有商品图")
                            .font(.footnote.weight(.medium))
                    }
                    .foregroundStyle(FitRoomTheme.secondary)
                }

                VStack {
                    Spacer()
                    HStack {
                        Text(focusedAsset.detail)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(FitRoomTheme.ink.opacity(0.7))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(.white.opacity(0.9), in: Capsule())
                        Spacer(minLength: 0)
                    }
                    .padding(10)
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

    /// 图上横滑切正面/背面
    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                if abs(value.translation.width) > 34 {
                    withAnimation(.easeInOut(duration: 0.16)) { showingBack.toggle() }
                }
            }
    }

    // MARK: - 正面 / 背面

    private var sideBar: some View {
        HStack(spacing: 8) {
            sideStepButton(forward: false)
            sideCenterButton
            sideStepButton(forward: true)
        }
        .frame(height: 52)
    }

    private func sideStepButton(forward: Bool) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.16)) { showingBack.toggle() }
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
        .accessibilityIdentifier(forward ? "wardrobeSideNext" : "wardrobeSidePrev")
        .accessibilityLabel(forward ? "切到另一面" : "切到另一面")
    }

    private var sideCenterButton: some View {
        VStack(spacing: 1) {
            Text(showingBack ? "背面" : "正面")
                .font(.system(size: 13.5, weight: .semibold))
            Text("点击切正/背面")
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
            withAnimation(.easeInOut(duration: 0.16)) { showingBack.toggle() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("wardrobeSideCenter")
        .accessibilityLabel("当前\(showingBack ? "背面" : "正面")，点击切换")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - 右侧窄栏

    private var railRows: [RailButton] {
        GarmentSlot.allCases.map { slot in
            let assetID = model.selection(for: slot)?.assetID ?? GarmentCatalog.assets(for: slot).first?.id
            let textureID = assetID.flatMap { GarmentCatalog.asset(id: $0)?.textureID }.flatMap { $0.isEmpty ? nil : $0 }
            return RailButton(
                id: slot.rawValue,
                title: slot.displayName,
                symbolName: slot.symbolName,
                thumbnailTextureID: textureID
            )
        }
    }

    // MARK: - 浮层内容：全部栏目

    @ViewBuilder
    private var pickerSections: some View {
        ForEach(GarmentSlot.allCases) { slot in
            let mine = GarmentCatalog.myAssets(for: slot)
            if !mine.isEmpty {
                PickerSection(title: "我的 · \(slot.displayName) \(mine.count)") {
                    ForEach(mine) { asset in
                        pickerTile(asset, isSelected: focusedAsset.id == asset.id)
                    }
                }
            }
            PickerSection(title: "内置 · \(slot.displayName)") {
                ForEach(GarmentCatalog.builtinAssets(for: slot)) { asset in
                    pickerTile(asset, isSelected: focusedAsset.id == asset.id)
                }
            }
        }
    }

    private func pickerTile(_ asset: GarmentAsset, isSelected: Bool) -> some View {
        Button {
            focus(asset)
            closePicker()
        } label: {
            GarmentTile(asset: asset, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("wardrobeItem-\(asset.id)")
        .accessibilityLabel(asset.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - 动作

    private func focus(_ asset: GarmentAsset) {
        focusedID = asset.id
        showingBack = false
        model.select(asset)
    }

    private func openPicker() {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
            showingPicker = true
        }
    }

    private func closePicker() {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.9)) {
            showingPicker = false
        }
    }
}

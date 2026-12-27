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
    @State private var importMode: ImportWizardView.Mode?
    /// 录入完成后 +1，用来触发整页重算（仓库每次都读磁盘）
    @State private var libraryVersion = 0
    @State private var itemToDelete: GarmentAsset?
    @State private var itemToRename: GarmentAsset?
    @State private var renameText = ""
    @State private var firstAppear = true

    private var focusedAsset: GarmentAsset {
        if let focusedID, let asset = GarmentCatalog.asset(id: focusedID) { return asset }
        if let worn = model.selection(for: .top), let asset = GarmentCatalog.asset(id: worn.assetID) {
            return asset
        }
        return GarmentCatalog.assets(for: .top).first ?? GarmentCatalog.placeholder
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
        .popover(isPresented: $showingAddOptions, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
            addMenu
                .presentationCompactAdaptation(.popover)
        }
        .sheet(item: $importMode) { mode in
            ImportWizardView(mode: mode) { _ in
                libraryVersion += 1
            }
        }
        .alert("重命名", isPresented: Binding(
            get: { itemToRename != nil },
            set: { if !$0 { itemToRename = nil } }
        )) {
            TextField("名称", text: $renameText)
            Button("取消", role: .cancel) { itemToRename = nil }
            Button("保存") {
                if let asset = itemToRename,
                   let item = ItemRepository.shared.item(id: "user:" + asset.id) {
                    if let updated = ItemRepository.shared.rename(item, to: renameText),
                       model.selection(for: updated.slot ?? asset.slot)?.assetID == asset.id {
                        // 名字变了，选择里存的是 id，不用动
                    }
                    libraryVersion += 1
                }
                itemToRename = nil
            }
        }
        .confirmationDialog("删除「\(itemToDelete?.name ?? "")」？", isPresented: Binding(
            get: { itemToDelete != nil },
            set: { if !$0 { itemToDelete = nil } }
        ), titleVisibility: .visible) {
            Button("删除", role: .destructive) { deleteFocused() }
            Button("取消", role: .cancel) { itemToDelete = nil }
        } message: {
            Text("会从我的库删掉这张图和它的所有方位，删了不会自己回来。")
        }
        .onReceive(NotificationCenter.default.publisher(for: .fitRoomLibraryChanged)) { _ in
            libraryVersion += 1
        }
        .task {
            guard firstAppear else { return }
            firstAppear = false
            // 包内零素材：不再播种任何示例

        }
    }

    // MARK: - 左上角 ＋ 的弹层

    private var addMenu: some View {
        VStack(spacing: 0) {
            addMenuRow(
                symbol: "person.crop.rectangle",
                title: "录入人像",
                subtitle: "这个人 1–8 个方位",
                identifier: "wardrobeAddAvatar"
            ) {
                startImport(.avatar)
            }
            Rectangle().fill(FitRoomTheme.ink.opacity(0.06)).frame(height: 1)
            addMenuRow(
                symbol: "tshirt.fill",
                title: "录入衣服",
                subtitle: "这件衣服 1–8 个方位",
                identifier: "wardrobeAddGarment"
            ) {
                startImport(.garment)
            }
        }
        .frame(width: 248)
        .background(FitRoomTheme.surface)
    }

    private func addMenuRow(
        symbol: String,
        title: String,
        subtitle: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            showingAddOptions = false
            // 等 popover 收完再弹全屏录入，避免两层同时呈现被系统丢掉
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { action() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(FitRoomTheme.ink)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(FitRoomTheme.ink)
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(FitRoomTheme.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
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
            .accessibilityLabel("录入")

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
                        Image(systemName: focusedAsset.id.isEmpty ? "plus.rectangle.on.rectangle" : focusedAsset.slot.symbolName)
                            .font(.system(size: 30, weight: .ultraLight))
                        Text(focusedAsset.id.isEmpty ? "衣橱还是空的，点左上角 ＋ 从相册录入" : "这件还没有商品图")
                            .font(.footnote.weight(.medium))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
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
            let items = GarmentCatalog.assets(for: slot)
            if !items.isEmpty {
                PickerSection(title: "\(slot.displayName) \(items.count)") {
                    ForEach(items) { asset in
                        pickerTile(asset, isSelected: focusedAsset.id == asset.id)
                    }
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
        .contextMenu {
            if isUserItem(asset) {
                Button {
                    renameText = asset.name
                    itemToRename = asset
                } label: {
                    Label("重命名", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    itemToDelete = asset
                } label: {
                    Label("删除", systemImage: "trash")
                }
            } else {
                Text("示例素材，可直接删除（设置里可恢复）")
            }
        }
        .accessibilityIdentifier("wardrobeItem-\(asset.id)")
        .accessibilityLabel(asset.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - 动作

    private func isUserItem(_ asset: GarmentAsset) -> Bool {
        ItemRepository.shared.item(id: "user:" + asset.id) != nil
    }

    private func deleteFocused() {
        guard let asset = itemToDelete else { return }
        itemToDelete = nil
        if let item = ItemRepository.shared.item(id: "user:" + asset.id) {
            ItemRepository.shared.delete(item)
        }
        if model.selection(for: asset.slot)?.assetID == asset.id {
            model.remove(asset.slot)
        }
        focusedID = nil
        libraryVersion += 1
    }

    private func startImport(_ mode: ImportWizardView.Mode) {
        importMode = mode
    }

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

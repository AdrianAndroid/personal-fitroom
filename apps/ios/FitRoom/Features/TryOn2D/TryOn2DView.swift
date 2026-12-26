import SwiftUI

/// 2D 试穿：左边一张铺满的整图，右边一条固定窄栏；点栏位 → 从右向左滑出「全部栏目」浮层。
///
/// 这个页面只有三个固定块：顶部一条状态、左侧画布卡、右侧窄栏。浮层不占布局、点外部即收起。
struct TryOn2DView: View {
    @State private var topID = "top_gray_tshirt"
    @State private var bottomID = "bottom_jeans"
    @State private var shoesID = "shoes_af1"
    @State private var showingPicker = false
    @State private var savedNotice: String?

    private var combo: TryOn2DCombo? {
        TryOn2DLibrary.combo(top: topID, bottom: bottomID, shoes: shoesID)
    }

    private var image: UIImage? {
        guard let combo else { return nil }
        return TryOn2DLibrary.image(for: combo)
    }

    private var comboTitle: String {
        [topID, bottomID, shoesID]
            .compactMap { GarmentCatalog.asset(id: $0)?.name }
            .joined(separator: " · ")
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            HStack(spacing: 10) {
                canvasCard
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

            Spacer(minLength: 8)

            Text(comboTitle)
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
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(FitRoomTheme.ink.opacity(0.06))
        )
        .animation(.easeInOut(duration: 0.12), value: combo?.image)
    }

    // MARK: - 右侧窄栏

    private var railRows: [RailButton] {
        [
            RailButton(id: TryOn2DSlot.top.rawValue, title: "上衣", symbolName: "tshirt.fill", thumbnailTextureID: thumb(topID)),
            RailButton(id: TryOn2DSlot.bottom.rawValue, title: "下装", symbolName: "figure.stand", thumbnailTextureID: thumb(bottomID)),
            RailButton(id: TryOn2DSlot.shoes.rawValue, title: "鞋", symbolName: "shoe.fill", thumbnailTextureID: thumb(shoesID)),
            RailButton(id: "others", title: "其它", symbolName: "bag", thumbnailTextureID: nil, enabled: false)
        ]
    }

    private func thumb(_ assetID: String) -> String? {
        GarmentCatalog.asset(id: assetID)?.textureID
    }

    // MARK: - 浮层内容：全部栏目

    @ViewBuilder
    private var pickerSections: some View {
        PickerSection(title: "上衣") {
            ForEach(TryOn2DLibrary.options(for: .top)) { asset in
                pickerTile(asset: asset, isSelected: topID == asset.id, slot: .top)
            }
        }

        PickerSection(title: "下装") {
            ForEach(TryOn2DLibrary.options(for: .bottom)) { asset in
                pickerTile(asset: asset, isSelected: bottomID == asset.id, slot: .bottom)
            }
        }

        PickerSection(title: "鞋") {
            ForEach(TryOn2DLibrary.options(for: .shoes)) { asset in
                pickerTile(asset: asset, isSelected: shoesID == asset.id, slot: .shoes)
            }
        }

        VStack(alignment: .leading, spacing: 6) {
            Text("其它")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(FitRoomTheme.secondary)
            Text("外套、包、眼镜还没进入 2D 组合矩阵，等素材齐了再开放。")
                .font(.system(size: 11))
                .foregroundStyle(FitRoomTheme.secondary.opacity(0.8))
        }
    }

    private func pickerTile(asset: GarmentAsset, isSelected: Bool, slot: TryOn2DSlot) -> some View {
        Button {
            select(asset.id, for: slot)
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
            showingPicker = true
        }
    }

    private func closePicker() {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.9)) {
            showingPicker = false
        }
    }

    private func select(_ id: String, for slot: TryOn2DSlot) {
        switch slot {
        case .top: topID = id
        case .bottom: bottomID = id
        case .shoes: shoesID = id
        }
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

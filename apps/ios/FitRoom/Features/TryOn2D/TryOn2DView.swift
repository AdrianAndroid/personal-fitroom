import SwiftUI

/// 2D 试穿：先选上衣，再选下装和鞋，实时切到对应的整套搭配图。
/// 每张图都是提前用同一人偶 + 真实单品生成的，所以切换是瞬时的、离线可用。
struct TryOn2DView: View {
    @State private var activeSlot: TryOn2DSlot = .top
    @State private var topID = "top_gray_tshirt"
    @State private var bottomID = "bottom_jeans"
    @State private var shoesID = "shoes_af1"
    @State private var savedNotice: String?

    private var selection: [TryOn2DSlot: String] {
        [.top: topID, .bottom: bottomID, .shoes: shoesID]
    }

    private var currentCombo: TryOn2DCombo? {
        TryOn2DLibrary.combo(top: topID, bottom: bottomID, shoes: shoesID)
    }

    private var currentImage: UIImage? {
        guard let combo = currentCombo else { return nil }
        return TryOn2DLibrary.image(for: combo)
    }

    private var comboTitle: String {
        [topID, bottomID, shoesID]
            .compactMap { GarmentCatalog.asset(id: $0)?.name }
            .joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            Group {
                if TryOn2DLibrary.isEmpty {
                    ContentUnavailableView {
                        Label("还没有 2D 搭配图", systemImage: "square.grid.2x2")
                    } description: {
                        Text("2D 试穿依赖提前生成好的整套搭配图，当前资源包是空的。")
                    }
                } else {
                    content
                }
            }
            .background(FitRoomTheme.background.ignoresSafeArea())
            .navigationTitle("2D 试穿")
            .navigationBarTitleDisplayMode(.inline)
            .alert("已保存", isPresented: Binding(
                get: { savedNotice != nil },
                set: { if !$0 { savedNotice = nil } }
            )) {
                Button("好", role: .cancel) { savedNotice = nil }
            } message: {
                Text(savedNotice ?? "")
            }
        }
    }

    private var content: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 12) {
                    // 预览压到半屏以内，保证「类别 + 单品」两排在首屏就能看到
                    preview
                        .frame(maxHeight: geometry.size.height * 0.52)
                    summary
                    slotChips
                    garmentRow
                    footnote
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: - 预览

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(FitRoomTheme.surface)
            if let image = currentImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .accessibilityIdentifier("tryOn2DImage")
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.system(size: 30, weight: .light))
                    Text("这套组合还没有生成")
                        .font(.footnote.weight(.medium))
                    Text("换个上衣 / 下装 / 鞋试试")
                        .font(.caption2)
                }
                .foregroundStyle(FitRoomTheme.secondary)
                .accessibilityIdentifier("tryOn2DMissing")
            }
        }
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 8) {
                Button {
                    save()
                } label: {
                    actionBadge(symbol: "square.and.arrow.down")
                }
                .buttonStyle(.plain)
                .disabled(currentImage == nil)
                .accessibilityLabel("保存这套搭配到相册")

                if let image = currentImage {
                    ShareLink(item: Image(uiImage: image), preview: SharePreview(comboTitle, image: Image(uiImage: image))) {
                        actionBadge(symbol: "square.and.arrow.up")
                    }
                    .accessibilityLabel("分享这套搭配")
                }
            }
            .padding(10)
        }
    }

    private func actionBadge(symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(FitRoomTheme.ink)
            .frame(width: 34, height: 34)
            .background(FitRoomTheme.surface.opacity(0.92), in: Circle())
            .overlay(Circle().stroke(FitRoomTheme.ink.opacity(0.08)))
    }

    private var summary: some View {
        VStack(spacing: 4) {
            Text(comboTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitRoomTheme.ink)
                .multilineTextAlignment(.center)
            Text("共 \(TryOn2DLibrary.allCombos.count) 套可切换组合 · 离线预览")
                .font(.caption2)
                .foregroundStyle(FitRoomTheme.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 选择

    private var slotChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(TryOn2DSlot.allCases) { slot in
                    let isActive = slot == activeSlot
                    Button {
                        activeSlot = slot
                    } label: {
                        Label(slot.title, systemImage: slot.symbolName)
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .foregroundStyle(isActive ? FitRoomTheme.surface : FitRoomTheme.ink)
                            .background(
                                isActive ? FitRoomTheme.ink : FitRoomTheme.surface,
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tryOn2DSlot-\(slot.rawValue)")
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private var garmentRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(TryOn2DLibrary.options(for: activeSlot)) { asset in
                    let isSelected = selection[activeSlot] == asset.id
                    Button {
                        select(asset.id, for: activeSlot)
                    } label: {
                        garmentCell(asset, isSelected: isSelected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("tryOn2DItem-\(asset.id)")
                    .accessibilityLabel(asset.name)
                }
            }
            .padding(.vertical, 2)
            .padding(.horizontal, 2)
        }
    }

    private func garmentCell(_ asset: GarmentAsset, isSelected: Bool) -> some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(FitRoomTheme.surface)
                if let thumb = GarmentTextures.thumbnail(asset.textureID) {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFit()
                        .padding(4)
                }
            }
            .frame(width: 78, height: 96)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isSelected ? FitRoomTheme.ink : Color.clear, lineWidth: 2)
            )

            Text(asset.name)
                .font(.caption2.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? FitRoomTheme.ink : FitRoomTheme.secondary)
                .lineLimit(1)
        }
        .frame(width: 78)
    }

    private var footnote: some View {
        Text("2D 试穿目前覆盖上衣 / 下装 / 鞋。外套、包和眼镜还是模板阶段，等素材齐了再纳入。")
            .font(.caption2)
            .foregroundStyle(FitRoomTheme.secondary)
            .multilineTextAlignment(.center)
            .padding(.top, 4)
    }

    // MARK: - 动作

    private func select(_ id: String, for slot: TryOn2DSlot) {
        switch slot {
        case .top: topID = id
        case .bottom: bottomID = id
        case .shoes: shoesID = id
        }
    }

    private func save() {
        guard let image = currentImage else {
            savedNotice = "这套组合还没有图，无法保存。"
            return
        }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        savedNotice = "已写入相册「最近项目」。"
    }
}

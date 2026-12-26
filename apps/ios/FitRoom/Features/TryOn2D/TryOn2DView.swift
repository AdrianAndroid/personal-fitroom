import SwiftUI

/// 2D 试穿：全屏画布 + 右侧分类竖栏 + 锚定单品条，单屏无滚动。
///
/// 对应线框图：画布占满屏幕，右侧一列「上衣 / 下衣 / 鞋 / 其它」，
/// 点某一类就从那一行的位置向左滑出该类别的单品条。
struct TryOn2DView: View {
    @State private var activeID: String? = TryOn2DSlot.top.rawValue
    @State private var railCollapsed = false
    @State private var topID = "top_gray_tshirt"
    @State private var bottomID = "bottom_jeans"
    @State private var shoesID = "shoes_af1"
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

    private var activeSlot: TryOn2DSlot? {
        activeID.flatMap(TryOn2DSlot.init(rawValue:))
    }

    var body: some View {
        GeometryReader { geometry in
            let layout = SlotRailLayout(
                rowCount: rows.count,
                containerSize: geometry.size,
                collapsed: railCollapsed
            )

            ZStack(alignment: .topLeading) {
                canvas(in: geometry)
                overlayHeader

                SlotRail(
                    rows: rows,
                    layout: layout,
                    activeID: $activeID,
                    collapsed: $railCollapsed
                )

                if let slot = activeSlot, let index = rows.firstIndex(where: { $0.id == slot.rawValue }) {
                    AnchoredStrip(layout: layout, anchorIndex: index) {
                        ForEach(TryOn2DLibrary.options(for: slot)) { asset in
                            Button {
                                select(asset.id, for: slot)
                            } label: {
                                GarmentTile(asset: asset, isSelected: selectedID(for: slot) == asset.id)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("tryOn2DItem-\(asset.id)")
                            .accessibilityLabel(asset.name)
                        }
                    }
                    .accessibilityIdentifier("tryOn2DStrip-\(slot.rawValue)")
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: activeID)
            .animation(.spring(response: 0.32, dampingFraction: 0.86), value: railCollapsed)
        }
        .background(Color.white.ignoresSafeArea())
        .alert("已保存", isPresented: Binding(
            get: { savedNotice != nil },
            set: { if !$0 { savedNotice = nil } }
        )) {
            Button("好", role: .cancel) { savedNotice = nil }
        } message: {
            Text(savedNotice ?? "")
        }
    }

    // MARK: - 竖栏内容

    private var rows: [SlotRailRow] {
        [
            SlotRailRow(
                id: TryOn2DSlot.top.rawValue,
                title: "上衣",
                symbolName: "tshirt.fill",
                thumbnailTextureID: thumb(for: topID)
            ),
            SlotRailRow(
                id: TryOn2DSlot.bottom.rawValue,
                title: "下装",
                symbolName: "figure.stand",
                thumbnailTextureID: thumb(for: bottomID)
            ),
            SlotRailRow(
                id: TryOn2DSlot.shoes.rawValue,
                title: "鞋",
                symbolName: "shoe.fill",
                thumbnailTextureID: thumb(for: shoesID)
            ),
            SlotRailRow(
                id: "others",
                title: "其它",
                symbolName: "bag",
                thumbnailTextureID: nil,
                enabled: false
            )
        ]
    }

    private func thumb(for assetID: String) -> String? {
        GarmentCatalog.asset(id: assetID)?.textureID
    }

    // MARK: - 画布

    private func canvas(in geometry: GeometryProxy) -> some View {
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
        .clipped()
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.12), value: combo?.image)
    }

    // MARK: - 左上角浮层

    private var overlayHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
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
            }

            Text(comboTitle)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(FitRoomTheme.ink)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .padding(.leading, 12)
        .padding(.top, 8)
    }

    private func badge(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(FitRoomTheme.ink)
            .frame(width: 34, height: 34)
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().stroke(FitRoomTheme.ink.opacity(0.08)))
    }

    // MARK: - 动作

    private func selectedID(for slot: TryOn2DSlot) -> String {
        switch slot {
        case .top: return topID
        case .bottom: return bottomID
        case .shoes: return shoesID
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

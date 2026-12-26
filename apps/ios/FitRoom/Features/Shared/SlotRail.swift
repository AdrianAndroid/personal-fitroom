import SwiftUI

/// 右侧固定窄栏的一行（不展开，点了只负责弹出选择面板）
struct RailButton: Identifiable {
    let id: String
    let title: String
    let symbolName: String
    /// 当前穿的那件的缩略图，没有就用图标
    let thumbnailTextureID: String?
    var enabled: Bool = true
}

/// 右侧固定窄栏：只占固定宽度，不随状态变宽
struct TryOnRail: View {
    let rows: [RailButton]
    var width: CGFloat = 62
    var onTap: (RailButton) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                Button {
                    guard row.enabled else { return }
                    onTap(row)
                } label: {
                    VStack(spacing: 5) {
                        if let textureID = row.thumbnailTextureID,
                           let thumb = GarmentTextures.thumbnail(textureID) {
                            Image(uiImage: thumb)
                                .resizable()
                                .scaledToFit()
                                .frame(height: 26)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        } else {
                            Image(systemName: row.symbolName)
                                .font(.system(size: 18, weight: .regular))
                        }

                        Text(row.title)
                            .font(.system(size: 10.5))
                            .lineLimit(1)
                    }
                    .foregroundStyle(FitRoomTheme.ink)
                    .frame(width: width)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!row.enabled)
                .opacity(row.enabled ? 1 : 0.35)
                .accessibilityIdentifier("rail-\(row.id)")
                .accessibilityLabel(row.title)

                if index < rows.count - 1 {
                    Divider().opacity(0.15).padding(.horizontal, 12)
                }
            }
        }
        .frame(width: width)
        .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(FitRoomTheme.ink.opacity(0.08))
        )
    }
}

/// 从右向左滑入的选择浮层：悬浮在界面上、不占布局，点外部（暗区）或关闭按钮收起
struct SlideInPicker<Content: View>: View {
    @Binding var isPresented: Bool
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .trailing) {
                if isPresented {
                    Color.black.opacity(0.16)
                        .contentShape(Rectangle())
                        .onTapGesture { dismiss() }
                        .transition(.opacity)

                    panel(width: min(330, geometry.size.width * 0.84), height: geometry.size.height)
                        .transition(.move(edge: .trailing))
                }
            }
            .animation(.spring(response: 0.34, dampingFraction: 0.88), value: isPresented)
        }
    }

    private func panel(width: CGFloat, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FitRoomTheme.ink)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(FitRoomTheme.secondary)
                        .frame(width: 28, height: 28)
                        .background(FitRoomTheme.background, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pickerClose")
                .accessibilityLabel("关闭")
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    content
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .frame(width: width, height: height)
        .background(FitRoomTheme.surface)
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: 22,
                bottomLeadingRadius: 22,
                bottomTrailingRadius: 0,
                topTrailingRadius: 0,
                style: .continuous
            )
        )
        .shadow(color: .black.opacity(0.12), radius: 18, x: -6, y: 0)
    }

    private func dismiss() {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.9)) {
            isPresented = false
        }
    }
}

/// 浮层里一个栏目：标题 + 三列网格
struct PickerSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(FitRoomTheme.secondary)

            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                content
            }
        }
    }
}

/// 单品卡：2D 与 3D 共用同一尺寸与选中表现
struct GarmentTile: View {
    let asset: GarmentAsset?
    let title: String
    let symbolName: String
    let isSelected: Bool
    var removalStyle: Bool = false

    init(asset: GarmentAsset, isSelected: Bool) {
        self.asset = asset
        self.title = asset.name
        self.symbolName = asset.slot.symbolName
        self.isSelected = isSelected
    }

    /// 「不穿 / 拍照录入」这类特殊格
    init(title: String, symbolName: String, isSelected: Bool = false, removalStyle: Bool = false) {
        self.asset = nil
        self.title = title
        self.symbolName = symbolName
        self.isSelected = isSelected
        self.removalStyle = removalStyle
    }

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(FitRoomTheme.background)
                if let asset, let thumb = GarmentTextures.thumbnail(asset.textureID) {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFit()
                        .padding(4)
                } else {
                    Image(systemName: symbolName)
                        .font(.system(size: 19, weight: .light))
                        .foregroundStyle(removalStyle ? FitRoomTheme.warning : FitRoomTheme.accent)
                }
            }
            .frame(height: 74)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? FitRoomTheme.ink : Color.clear, lineWidth: 2)
            )

            Text(title)
                .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? FitRoomTheme.ink : FitRoomTheme.secondary)
                .lineLimit(1)
        }
    }
}

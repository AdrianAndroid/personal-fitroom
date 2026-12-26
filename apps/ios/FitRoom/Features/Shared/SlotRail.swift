import SwiftUI

/// 右侧分类竖栏的一行
struct SlotRailRow: Identifiable {
    let id: String
    let title: String
    let symbolName: String
    /// 该类别当前穿的那件的缩略图，收起态也用它当图标
    let thumbnailTextureID: String?
    var enabled: Bool = true
}

/// 竖栏与锚定单品条共用的几何：两边页面算出来的位置必须一致，否则条会对不上行
struct SlotRailLayout {
    let rowCount: Int
    let containerSize: CGSize
    let collapsed: Bool

    let expandedWidth: CGFloat = 96
    let collapsedWidth: CGFloat = 56
    let trailingGap: CGFloat = 12
    let collapseBarHeight: CGFloat = 30
    let verticalPadding: CGFloat = 8

    var width: CGFloat { collapsed ? collapsedWidth : expandedWidth }

    var height: CGFloat {
        let ideal = CGFloat(rowCount) * 96 + collapseBarHeight + verticalPadding * 2
        return min(containerSize.height * 0.74, ideal)
    }

    var cellHeight: CGFloat {
        (height - verticalPadding * 2 - collapseBarHeight) / CGFloat(max(rowCount, 1))
    }

    var top: CGFloat { (containerSize.height - height) / 2 }
    var centerX: CGFloat { containerSize.width - trailingGap - width / 2 }

    func centerY(index: Int) -> CGFloat {
        top + verticalPadding + cellHeight * (CGFloat(index) + 0.5)
    }

    /// 单品条可用宽度：左侧留 12，右侧贴竖栏左边 10
    var stripWidth: CGFloat {
        max(containerSize.width - width - trailingGap - 10 - 12, 120)
    }
}

/// 右侧常驻分类竖栏，点某一行 → 该行的单品条从左边滑出
struct SlotRail: View {
    let rows: [SlotRailRow]
    let layout: SlotRailLayout
    @Binding var activeID: String?
    @Binding var collapsed: Bool
    var onToggleCollapse: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                cell(row)
                if index < rows.count - 1 {
                    Divider().opacity(0.18)
                }
            }

            Button {
                collapsed.toggle()
                onToggleCollapse()
            } label: {
                Image(systemName: collapsed ? "chevron.left" : "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(FitRoomTheme.secondary)
                    .frame(width: layout.width, height: layout.collapseBarHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("slotRailToggle")
            .accessibilityLabel(collapsed ? "展开分类栏" : "收起分类栏")
        }
        .frame(width: layout.width, height: layout.height)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(FitRoomTheme.ink.opacity(0.08))
        )
        .position(x: layout.centerX, y: layout.containerSize.height / 2)
    }

    private func cell(_ row: SlotRailRow) -> some View {
        let isActive = activeID == row.id
        return Button {
            guard row.enabled else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                activeID = isActive ? nil : row.id
            }
        } label: {
            VStack(spacing: 4) {
                if let textureID = row.thumbnailTextureID,
                   let thumb = GarmentTextures.thumbnail(textureID) {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFit()
                        .frame(height: collapsed ? 24 : 28)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    Image(systemName: row.symbolName)
                        .font(.system(size: 16, weight: .regular))
                }

                Text(row.title)
                    .font(.system(size: 10.5, weight: isActive ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? Color.white : FitRoomTheme.ink)
            .frame(width: layout.width, height: layout.cellHeight)
            .background(isActive ? FitRoomTheme.ink : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!row.enabled)
        .opacity(row.enabled ? 1 : 0.42)
        .accessibilityIdentifier("slotRail-\(row.id)")
        .accessibilityLabel(row.title)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// 锚定在被点分类行上的单品条：垂直中心对齐行中心，越界只做最小位移
struct AnchoredStrip<Content: View>: View {
    let layout: SlotRailLayout
    let anchorIndex: Int
    @ViewBuilder var content: Content

    private let stripHeight: CGFloat = 133
    private let topLimit: CGFloat = 96
    private let bottomGap: CGFloat = 12

    var body: some View {
        let target = layout.centerY(index: anchorIndex) - stripHeight / 2
        let y = min(max(target, topLimit), layout.containerSize.height - stripHeight - bottomGap)

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                content
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(width: layout.stripWidth, height: stripHeight, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(FitRoomTheme.ink.opacity(0.08))
        )
        .offset(x: 12, y: y)
        .transition(
            .asymmetric(
                insertion: .scale(scale: 0.94, anchor: .trailing).combined(with: .opacity),
                removal: .opacity
            )
        )
    }
}

/// 单品卡：2D 与 3D 共用同一尺寸与选中表现
struct GarmentTile: View {
    let asset: GarmentAsset?
    let title: String
    let symbolName: String
    let isSelected: Bool
    var removalLabel: String?

    init(asset: GarmentAsset, isSelected: Bool) {
        self.asset = asset
        self.title = asset.name
        self.symbolName = asset.slot.symbolName
        self.isSelected = isSelected
        self.removalLabel = nil
    }

    /// 「不穿 / 移除」这类特殊格
    init(title: String, symbolName: String, isSelected: Bool = false, removalLabel: String? = nil) {
        self.asset = nil
        self.title = title
        self.symbolName = symbolName
        self.isSelected = isSelected
        self.removalLabel = removalLabel
    }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.85))
                if let asset, let thumb = GarmentTextures.thumbnail(asset.textureID) {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFit()
                        .padding(3)
                } else {
                    Image(systemName: symbolName)
                        .font(.system(size: 18, weight: .light))
                        .foregroundStyle(removalLabel == nil ? FitRoomTheme.accent : FitRoomTheme.warning)
                }
            }
            .frame(width: 72, height: 86)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? FitRoomTheme.ink : Color.clear, lineWidth: 2)
            )

            Text(title)
                .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? FitRoomTheme.ink : FitRoomTheme.secondary)
                .lineLimit(1)
        }
        .frame(width: 72)
    }
}
